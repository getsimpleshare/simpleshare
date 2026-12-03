import 'dart:async';
import 'dart:io';

import 'package:simpleshare/core/security/local_network_policy.dart';
import 'package:simpleshare/core/utils/app_logger.dart';
import 'package:simpleshare/features/connections/domain/connection_record.dart';
import 'package:simpleshare/features/devices/data/paired_devices_repository.dart';
import 'package:simpleshare/features/devices/domain/paired_device.dart';
import 'package:simpleshare/features/discovery/discovery_service.dart';
import 'package:simpleshare/features/pairing/data/pairing_http_client.dart';
import 'package:simpleshare/features/pairing/data/pairing_session_manager.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/discovered_device.dart';

/// Central coordinator for discovery state, pairing handshakes,
/// active connections, and persisted paired devices.
class ConnectionManager {
  ConnectionManager({
    required DiscoveryService discoveryService,
    required PairingSessionManager pairingSessionManager,
    required PairingHttpClient pairingClient,
    required PairedDevicesRepository pairedDevicesRepository,
    required DeviceIdentity Function() getIdentity,
    required int? Function() getHttpPort,
    DateTime Function()? now,
  }) : _discoveryService = discoveryService,
       _pairingSessionManager = pairingSessionManager,
       _pairingClient = pairingClient,
       _pairedDevicesRepository = pairedDevicesRepository,
       _getIdentity = getIdentity,
       _getHttpPort = getHttpPort,
       _now = now ?? DateTime.now {
    _pairingSessionManager.attachCallbacks(
      onPeerPaired: _handleInboundPaired,
      onPeerDisconnected: _handleInboundDisconnected,
    );

    _loadInitialPairedDevices();
    _syncDiscoveredDevices(_discoveryService.currentDevices);

    _discoverySubscription = _discoveryService.devicesStream.listen(
      _syncDiscoveredDevices,
    );
    _incomingSubscription = _pairingSessionManager.incomingRequestsStream
        .listen(_syncIncomingRequests);
  }

  final DiscoveryService _discoveryService;
  final PairingSessionManager _pairingSessionManager;
  final PairingHttpClient _pairingClient;
  final PairedDevicesRepository _pairedDevicesRepository;
  final DeviceIdentity Function() _getIdentity;
  final int? Function() _getHttpPort;
  final DateTime Function() _now;
  final AppLogger _logger = const AppLogger('ConnectionManager');

  final StreamController<ConnectionManagerState> _stateController =
      StreamController<ConnectionManagerState>.broadcast();

  final Map<String, DiscoveredDevice> _discoveredById =
      <String, DiscoveredDevice>{};
  final Map<String, PairedDevice> _pairedById = <String, PairedDevice>{};
  final Map<String, ConnectionStatus> _liveStatusById =
      <String, ConnectionStatus>{};
  final Map<String, String?> _errorsById = <String, String?>{};
  final Set<String> _inFlightKeys = <String>{};
  final Set<String> _cancelledKeys = <String>{};

  List<IncomingConnectionRequest> _incomingRequests =
      const <IncomingConnectionRequest>[];
  PairingAttemptState? _activeAttempt;

  StreamSubscription<List<DiscoveredDevice>>? _discoverySubscription;
  StreamSubscription<List<IncomingConnectionRequest>>? _incomingSubscription;

  Stream<ConnectionManagerState> get stateStream => _stateController.stream;

  ConnectionManagerState get currentState => _buildState();

  void _loadInitialPairedDevices() {
    for (final paired in _pairedDevicesRepository.loadAll()) {
      _pairedById[paired.deviceId] = paired;
      _liveStatusById[paired.deviceId] = ConnectionStatus.paired;
    }
  }

  void _syncDiscoveredDevices(List<DiscoveredDevice> devices) {
    _discoveredById
      ..clear()
      ..addEntries(devices.map((d) => MapEntry(d.deviceId, d)));
    _emitState();
  }

  void _syncIncomingRequests(List<IncomingConnectionRequest> requests) {
    _incomingRequests = requests;
    _emitState();
  }

  Future<PeerConnectionRecord?> connectToDiscoveredDevice(
    DiscoveredDevice device,
  ) {
    return _executeOutboundPairing(
      inFlightKey: 'device:${device.deviceId}',
      targetDeviceId: device.deviceId,
      targetLabel: device.deviceName,
      targetIp: device.ipAddress,
      targetPort: device.httpPort,
      method: ConnectionMethod.discovery,
    );
  }

  Future<PeerConnectionRecord?> connectViaQr(PairingQrPayload payload) {
    if (payload.isExpired(_now())) {
      _setAttempt(
        PairingAttemptState(
          targetLabel: payload.deviceName,
          method: ConnectionMethod.qr,
          status: ConnectionStatus.failed,
          errorMessage: 'QR code has expired. Generate a fresh QR code.',
        ),
      );
      return Future<PeerConnectionRecord?>.value(null);
    }

    return _executeOutboundPairing(
      inFlightKey: 'device:${payload.deviceId}',
      targetDeviceId: payload.deviceId,
      targetLabel: payload.deviceName,
      targetIp: payload.ip,
      targetPort: payload.port,
      method: ConnectionMethod.qr,
      pairingSessionId: payload.pairingSessionId,
      pairingToken: payload.pairingToken,
    );
  }

  Future<PeerConnectionRecord?> connectManually({
    required String ipAddress,
    required int port,
    String? pairingSessionId,
    String? pairingToken,
  }) {
    final parsed = InternetAddress.tryParse(ipAddress.trim());
    if (parsed == null || !LocalNetworkPolicy.isUsableIpv4(parsed)) {
      _setAttempt(
        PairingAttemptState(
          targetLabel: '$ipAddress:$port',
          method: ConnectionMethod.manual,
          status: ConnectionStatus.failed,
          errorMessage: 'Enter a valid local IPv4 address (e.g. 192.168.1.24).',
        ),
      );
      return Future<PeerConnectionRecord?>.value(null);
    }

    if (port < 1 || port > 65535) {
      _setAttempt(
        PairingAttemptState(
          targetLabel: '${parsed.address}:$port',
          method: ConnectionMethod.manual,
          status: ConnectionStatus.failed,
          errorMessage: 'Port must be between 1 and 65535.',
        ),
      );
      return Future<PeerConnectionRecord?>.value(null);
    }

    return _executeOutboundPairing(
      inFlightKey: 'endpoint:${parsed.address}:$port',
      targetLabel: '${parsed.address}:$port',
      targetIp: parsed.address,
      targetPort: port,
      method: ConnectionMethod.manual,
      pairingSessionId: pairingSessionId,
      pairingToken: pairingToken,
    );
  }

  void cancelActiveAttempt() {
    for (final key in _inFlightKeys) {
      _cancelledKeys.add(key);
    }
    _activeAttempt = null;
    _emitState();
  }

  void clearAttemptStatus() {
    _activeAttempt = null;
    _emitState();
  }

  void acceptIncomingRequest(String handshakeId) {
    _pairingSessionManager.acceptRequest(handshakeId);
  }

  void declineIncomingRequest(String handshakeId) {
    _pairingSessionManager.declineRequest(handshakeId);
  }

  Future<void> disconnectDevice(String deviceId) async {
    final record = currentState.findById(deviceId);
    if (record != null) {
      await _pairingClient.notifyDisconnect(
        targetIp: record.ipAddress,
        targetPort: record.httpPort,
        localDeviceId: _getIdentity().deviceId,
      );
    }

    _liveStatusById[deviceId] = ConnectionStatus.disconnected;
    _errorsById.remove(deviceId);
    _emitState();
  }

  Future<void> forgetDevice(String deviceId) async {
    final record = currentState.findById(deviceId);
    if (record != null && record.status == ConnectionStatus.connected) {
      await _pairingClient.notifyDisconnect(
        targetIp: record.ipAddress,
        targetPort: record.httpPort,
        localDeviceId: _getIdentity().deviceId,
      );
    }

    await _pairedDevicesRepository.removeDevice(deviceId);
    _pairedById.remove(deviceId);
    _liveStatusById.remove(deviceId);
    _errorsById.remove(deviceId);
    _emitState();
  }

  Future<void> toggleFavorite(String deviceId) async {
    final existing = _pairedById[deviceId];
    final target = existing ?? _createSavedShellFromDiscovered(deviceId);
    if (target == null) return;
    final updated = target.copyWith(isFavorite: !target.isFavorite);
    await _pairedDevicesRepository.saveDevice(updated);
    _pairedById[deviceId] = updated;
    _emitState();
  }

  Future<void> setDeviceAlias(String deviceId, String? alias) async {
    final existing = _pairedById[deviceId];
    final target = existing ?? _createSavedShellFromDiscovered(deviceId);
    if (target == null) return;
    final cleaned = alias?.trim();
    final updated = target.copyWith(
      alias: () => (cleaned == null || cleaned.isEmpty) ? null : cleaned,
    );
    await _pairedDevicesRepository.saveDevice(updated);
    _pairedById[deviceId] = updated;
    _emitState();
  }

  Future<void> markDeviceUsed(String deviceId) async {
    final existing = _pairedById[deviceId];
    final target = existing ?? _createSavedShellFromDiscovered(deviceId);
    if (target == null) return;
    final updated = target.copyWith(lastUsedAt: () => _now().toUtc());
    await _pairedDevicesRepository.saveDevice(updated);
    _pairedById[deviceId] = updated;
    _emitState();
  }

  Future<void> setTrustSettings(
    String deviceId, {
    bool? requireConfirmation,
    bool? fastAcceptEnabled,
  }) async {
    final existing = _pairedById[deviceId];
    if (existing == null) return;
    final updated = existing.copyWith(
      requireConfirmation: requireConfirmation,
      fastAcceptEnabled: fastAcceptEnabled,
    );
    await _pairedDevicesRepository.saveDevice(updated);
    _pairedById[deviceId] = updated;
    _emitState();
  }

  Future<void> clearRecentHistory() async {
    final refreshed = await _pairedDevicesRepository.clearRecentUsage();
    for (final d in refreshed) {
      _pairedById[d.deviceId] = d;
    }
    _emitState();
  }

  PairedDevice? _createSavedShellFromDiscovered(String deviceId) {
    final d = _discoveredById[deviceId];
    if (d == null) return null;
    return PairedDevice(
      deviceId: d.deviceId,
      deviceName: d.deviceName,
      platform: d.platform,
      lastIpAddress: d.ipAddress,
      lastHttpPort: d.httpPort,
      capabilities: d.capabilities,
      lastConnectedAt: _now().toUtc(),
      connectionMethod: ConnectionMethod.discovery,
    );
  }

  Future<PeerConnectionRecord?> _executeOutboundPairing({
    required String inFlightKey,
    String? targetDeviceId,
    required String targetLabel,
    required String targetIp,
    required int targetPort,
    required ConnectionMethod method,
    String? pairingSessionId,
    String? pairingToken,
  }) async {
    if (_inFlightKeys.contains(inFlightKey)) {
      _logger.info('Ignoring duplicate simultaneous pairing for $inFlightKey');
      return null;
    }

    final localPort = _getHttpPort();
    if (localPort == null || localPort <= 0) {
      _setAttempt(
        PairingAttemptState(
          targetLabel: targetLabel,
          method: method,
          status: ConnectionStatus.failed,
          errorMessage: 'Local HTTP server is not running yet.',
        ),
      );
      return null;
    }

    _inFlightKeys.add(inFlightKey);
    _cancelledKeys.remove(inFlightKey);
    if (targetDeviceId != null) {
      _liveStatusById[targetDeviceId] = ConnectionStatus.connecting;
      _errorsById.remove(targetDeviceId);
    }
    _setAttempt(
      PairingAttemptState(
        targetLabel: targetLabel,
        method: method,
        status: ConnectionStatus.connecting,
      ),
    );

    try {
      final pairedPeer = await _pairingClient.pairWithPeer(
        targetIp: targetIp,
        targetPort: targetPort,
        localIdentity: _getIdentity(),
        localHttpPort: localPort,
        method: method,
        pairingSessionId: pairingSessionId,
        pairingToken: pairingToken,
        isCancelled: () => _cancelledKeys.contains(inFlightKey),
        onStageChanged: (stage) {
          if (targetDeviceId != null) {
            _liveStatusById[targetDeviceId] = stage;
          }
          _setAttempt(
            PairingAttemptState(
              targetLabel: targetLabel,
              method: method,
              status: stage,
            ),
          );
        },
      );

      final prior = _pairedById[pairedPeer.deviceId];
      final saved = PairedDevice(
        deviceId: pairedPeer.deviceId,
        deviceName: pairedPeer.deviceName,
        platform: pairedPeer.platform,
        lastIpAddress: pairedPeer.ipAddress,
        lastHttpPort: pairedPeer.httpPort,
        capabilities: pairedPeer.capabilities,
        lastConnectedAt: _now().toUtc(),
        connectionMethod: method,
        isFavorite: prior?.isFavorite ?? false,
        alias: prior?.alias,
        lastUsedAt: _now().toUtc(),
        requireConfirmation: prior?.requireConfirmation ?? true,
        fastAcceptEnabled: prior?.fastAcceptEnabled ?? false,
      );
      await _pairedDevicesRepository.saveDevice(saved);
      _pairedById[saved.deviceId] = saved;
      _liveStatusById[saved.deviceId] = ConnectionStatus.connected;
      _errorsById.remove(saved.deviceId);

      _setAttempt(
        PairingAttemptState(
          targetLabel: saved.deviceName,
          method: method,
          status: ConnectionStatus.connected,
          pairedDeviceId: saved.deviceId,
        ),
      );
      return currentState.findById(saved.deviceId);
    } on PairingException catch (error) {
      if (targetDeviceId != null) {
        _liveStatusById[targetDeviceId] = ConnectionStatus.failed;
        _errorsById[targetDeviceId] = error.message;
      }
      _setAttempt(
        PairingAttemptState(
          targetLabel: targetLabel,
          method: method,
          status: error.kind == PairingErrorKind.cancelled
              ? ConnectionStatus.disconnected
              : ConnectionStatus.failed,
          errorMessage: error.message,
        ),
      );
      return null;
    } catch (error) {
      final message = 'Unexpected pairing error: $error';
      if (targetDeviceId != null) {
        _liveStatusById[targetDeviceId] = ConnectionStatus.failed;
        _errorsById[targetDeviceId] = message;
      }
      _setAttempt(
        PairingAttemptState(
          targetLabel: targetLabel,
          method: method,
          status: ConnectionStatus.failed,
          errorMessage: message,
        ),
      );
      return null;
    } finally {
      _inFlightKeys.remove(inFlightKey);
      _cancelledKeys.remove(inFlightKey);
    }
  }

  Future<void> _handleInboundPaired(
    IncomingConnectionRequest request,
    List<String> capabilities,
  ) async {
    final prior = _pairedById[request.deviceId];
    final saved = PairedDevice(
      deviceId: request.deviceId,
      deviceName: request.deviceName,
      platform: request.platform,
      lastIpAddress: request.remoteIp,
      lastHttpPort: request.httpPort,
      capabilities: capabilities,
      lastConnectedAt: _now().toUtc(),
      connectionMethod: request.connectionMethod,
      isFavorite: prior?.isFavorite ?? false,
      alias: prior?.alias,
      lastUsedAt: prior?.lastUsedAt ?? _now().toUtc(),
      requireConfirmation: prior?.requireConfirmation ?? true,
      fastAcceptEnabled: prior?.fastAcceptEnabled ?? false,
    );
    await _pairedDevicesRepository.saveDevice(saved);
    _pairedById[saved.deviceId] = saved;
    _liveStatusById[saved.deviceId] = ConnectionStatus.connected;
    _errorsById.remove(saved.deviceId);
    _emitState();
  }

  Future<void> _handleInboundDisconnected(String deviceId) async {
    if (_pairedById.containsKey(deviceId) ||
        _discoveredById.containsKey(deviceId)) {
      _liveStatusById[deviceId] = ConnectionStatus.disconnected;
      _emitState();
    }
  }

  void _setAttempt(PairingAttemptState? attempt) {
    _activeAttempt = attempt;
    _emitState();
  }

  ConnectionManagerState _buildState() {
    final allIds = <String>{..._discoveredById.keys, ..._pairedById.keys};

    final peers = <PeerConnectionRecord>[];
    for (final id in allIds) {
      final discovered = _discoveredById[id];
      final paired = _pairedById[id];
      final liveStatus = _liveStatusById[id];

      final status =
          liveStatus ??
          (paired != null
              ? ConnectionStatus.paired
              : ConnectionStatus.discovered);

      peers.add(
        PeerConnectionRecord(
          deviceId: id,
          deviceName: discovered?.deviceName ?? paired!.deviceName,
          platform: discovered?.platform ?? paired!.platform,
          ipAddress: discovered?.ipAddress ?? paired!.lastIpAddress,
          httpPort: discovered?.httpPort ?? paired!.lastHttpPort,
          capabilities: discovered?.capabilities ?? paired!.capabilities,
          status: status,
          connectionMethod:
              paired?.connectionMethod ?? ConnectionMethod.discovery,
          isPaired: paired != null,
          isNearby: discovered != null,
          isFavorite: paired?.isFavorite ?? false,
          alias: paired?.alias,
          lastConnectedAt: paired?.lastConnectedAt,
          lastUsedAt: paired?.lastUsedAt,
          lastSeenAt: discovered?.lastSeen,
          requireConfirmation: paired?.requireConfirmation ?? true,
          fastAcceptEnabled: paired?.fastAcceptEnabled ?? false,
          lastError: _errorsById[id],
        ),
      );
    }

    peers.sort((a, b) {
      if (a.isFavorite != b.isFavorite) {
        return a.isFavorite ? -1 : 1;
      }
      final rankA = _statusSortRank(a.status);
      final rankB = _statusSortRank(b.status);
      if (rankA != rankB) return rankA.compareTo(rankB);
      if (a.lastUsedAt != null && b.lastUsedAt != null) {
        return b.lastUsedAt!.compareTo(a.lastUsedAt!);
      }
      if (a.lastUsedAt != null) return -1;
      if (b.lastUsedAt != null) return 1;
      return a.displayLabel.toLowerCase().compareTo(
        b.displayLabel.toLowerCase(),
      );
    });

    final pairedList = _pairedById.values.toList()
      ..sort((a, b) => b.lastConnectedAt.compareTo(a.lastConnectedAt));

    return ConnectionManagerState(
      peers: List<PeerConnectionRecord>.unmodifiable(peers),
      pairedDevices: List<PairedDevice>.unmodifiable(pairedList),
      incomingRequests: _incomingRequests,
      activeAttempt: _activeAttempt,
    );
  }

  int _statusSortRank(ConnectionStatus status) {
    return switch (status) {
      ConnectionStatus.connected => 0,
      ConnectionStatus.awaitingApproval => 1,
      ConnectionStatus.connecting => 2,
      ConnectionStatus.discovered => 3,
      ConnectionStatus.paired => 4,
      ConnectionStatus.disconnected => 5,
      ConnectionStatus.failed => 6,
    };
  }

  void _emitState() {
    if (!_stateController.isClosed) {
      _stateController.add(_buildState());
    }
  }

  Future<void> dispose() async {
    await _discoverySubscription?.cancel();
    await _incomingSubscription?.cancel();
    if (!_stateController.isClosed) {
      await _stateController.close();
    }
  }
}
