import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/networking/discovery_packet.dart';
import 'package:simpleshare/core/networking/discovery_transport.dart';
import 'package:simpleshare/core/platform/android_multicast_lock.dart';
import 'package:simpleshare/core/utils/app_logger.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/discovered_device.dart';

/// Coordinates peer discovery across one or more [DiscoveryTransport]s,
/// managing heartbeats, self-filtering, and stale device expiration.
class DiscoveryService {
  DiscoveryService({
    required List<DiscoveryTransport> transports,
    required MulticastLockManager multicastLockManager,
    required DeviceIdentity Function() getIdentity,
    required int? Function() getHttpPort,
    DateTime Function()? now,
    Duration heartbeatInterval = NetworkConstants.heartbeatInterval,
    Duration deviceTimeout = NetworkConstants.deviceTimeout,
    Duration pruneInterval = NetworkConstants.pruneInterval,
  }) : _transports = List<DiscoveryTransport>.unmodifiable(transports),
       _multicastLockManager = multicastLockManager,
       _getIdentity = getIdentity,
       _getHttpPort = getHttpPort,
       _now = now ?? DateTime.now,
       _heartbeatInterval = heartbeatInterval,
       _deviceTimeout = deviceTimeout,
       _pruneInterval = pruneInterval;

  final List<DiscoveryTransport> _transports;
  final MulticastLockManager _multicastLockManager;
  final DeviceIdentity Function() _getIdentity;
  final int? Function() _getHttpPort;
  final DateTime Function() _now;
  Duration _heartbeatInterval;
  final Duration _deviceTimeout;
  final Duration _pruneInterval;
  final AppLogger _logger = const AppLogger('DiscoveryService');

  Duration get heartbeatInterval => _heartbeatInterval;

  void updateHeartbeatInterval(Duration interval) {
    _heartbeatInterval = interval;
    if (_isRunning) {
      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
        unawaited(sendAnnouncementNow());
      });
    }
  }

  final Map<String, DiscoveredDevice> _devicesById =
      <String, DiscoveredDevice>{};
  final List<StreamSubscription<IncomingDiscoveryDatagram>> _subscriptions =
      <StreamSubscription<IncomingDiscoveryDatagram>>[];
  final StreamController<List<DiscoveredDevice>> _devicesController =
      StreamController<List<DiscoveredDevice>>.broadcast();

  Timer? _heartbeatTimer;
  Timer? _pruneTimer;
  bool _isRunning = false;

  bool get isRunning => _isRunning;
  Stream<List<DiscoveredDevice>> get devicesStream => _devicesController.stream;

  List<DiscoveredDevice> get currentDevices {
    final sorted = _devicesById.values.toList()
      ..sort(
        (a, b) =>
            a.deviceName.toLowerCase().compareTo(b.deviceName.toLowerCase()),
      );
    return List<DiscoveredDevice>.unmodifiable(sorted);
  }

  Future<void> start() async {
    if (_isRunning) return;

    await _multicastLockManager.acquire();

    var startedAnyTransport = false;
    for (final transport in _transports) {
      try {
        await transport.start();
        _subscriptions.add(
          transport.incomingDatagrams.listen(
            (datagram) => handleIncomingDatagram(
              datagram.data,
              datagram.sourceAddress,
              source: datagram.source,
            ),
            onError: (Object error) {
              _logger.warning('Discovery transport error', error);
            },
          ),
        );
        startedAnyTransport = true;
      } catch (error) {
        _logger.warning('Failed to start discovery transport', error);
      }
    }

    if (!startedAnyTransport) {
      await _multicastLockManager.release();
      throw StateError('No discovery transport could be started.');
    }

    _isRunning = true;
    await sendAnnouncementNow();

    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
      unawaited(sendAnnouncementNow());
    });
    _pruneTimer = Timer.periodic(_pruneInterval, (_) {
      pruneExpiredDevices();
    });
  }

  Future<void> stop() async {
    if (!_isRunning && _subscriptions.isEmpty) {
      await _multicastLockManager.release();
      return;
    }

    _isRunning = false;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _pruneTimer?.cancel();
    _pruneTimer = null;

    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();

    for (final transport in _transports) {
      await transport.stop();
    }

    await _multicastLockManager.release();
  }

  Future<void> sendAnnouncementNow() async {
    if (!_isRunning) return;
    final port = _getHttpPort();
    if (port == null || port <= 0) return;

    final identity = _getIdentity();
    final payload = DiscoveryPacket.helloFromIdentity(
      identity: identity,
      httpPort: port,
    ).toBytes();

    for (final transport in _transports) {
      if (transport.isActive) {
        await transport.sendAnnouncement(payload);
      }
    }
  }

  /// Processes a raw incoming datagram, validating its payload, filtering out
  /// this device's own ID, and recording [sourceAddress] as the peer IP.
  void handleIncomingDatagram(
    List<int> data,
    InternetAddress sourceAddress, {
    DiscoverySource source = DiscoverySource.multicast,
  }) {
    final packet = DiscoveryPacket.tryParse(data);
    if (packet == null) return;
    _upsertPeer(packet, sourceAddress, source);
  }

  /// Registers a peer received via two-way HTTP registration (`POST /api/v1/register`).
  DiscoveredDevice? registerHttpPeer({
    required DiscoveryPacket packet,
    required InternetAddress sourceAddress,
  }) {
    return _upsertPeer(packet, sourceAddress, DiscoverySource.httpRegister);
  }

  /// Targeted HTTP fallback registration against a known peer IP/port (e.g.
  /// saved paired IP or mobile hotspot gateway) when UDP multicast is blocked.
  Future<DiscoveredDevice?> probePeerHttp({
    required String ip,
    int port = NetworkConstants.preferredHttpPort,
  }) async {
    final localPort = _getHttpPort();
    if (localPort == null || localPort <= 0) return null;

    final client = HttpClient()
      ..connectionTimeout = const Duration(milliseconds: 1200);
    try {
      final uri = Uri(
        scheme: 'http',
        host: ip,
        port: port,
        path: NetworkConstants.registerEndpoint,
      );
      final req = await client
          .postUrl(uri)
          .timeout(const Duration(milliseconds: 1500));
      req.headers.contentType = ContentType.json;
      final localPacket = DiscoveryPacket.helloFromIdentity(
        identity: _getIdentity(),
        httpPort: localPort,
      );
      req.write(jsonEncode(localPacket.toJson()));
      final resp = await req.close().timeout(
        const Duration(milliseconds: 1500),
      );
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        await resp.drain<void>();
        return null;
      }
      final raw = await utf8
          .decodeStream(resp)
          .timeout(const Duration(milliseconds: 1500));
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final peerPacket = DiscoveryPacket.tryParseMap(decoded);
      if (peerPacket == null) return null;
      return _upsertPeer(
        peerPacket,
        InternetAddress(ip),
        DiscoverySource.httpRegister,
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Probes a small bounded list of known endpoints (`ip:port`) concurrently.
  Future<int> probeKnownEndpoints(
    Iterable<({String ip, int port})> endpoints,
  ) async {
    final targets = endpoints.take(12).toList(growable: false);
    if (targets.isEmpty) return 0;
    final results = await Future.wait(
      targets.map((e) => probePeerHttp(ip: e.ip, port: e.port)),
    );
    return results.whereType<DiscoveredDevice>().length;
  }

  DiscoveredDevice? _upsertPeer(
    DiscoveryPacket packet,
    InternetAddress sourceAddress,
    DiscoverySource source,
  ) {
    final selfId = _getIdentity().deviceId;
    if (packet.deviceId == selfId) {
      return null;
    }

    final peer = DiscoveredDevice(
      deviceId: packet.deviceId,
      deviceName: packet.deviceName,
      platform: packet.platform,
      protocolVersion: packet.protocolVersion,
      ipAddress: sourceAddress.address,
      httpPort: packet.httpPort,
      capabilities: packet.capabilities,
      lastSeen: _now(),
      source: source,
    );

    final existing = _devicesById[peer.deviceId];
    final changed =
        existing == null ||
        existing.deviceName != peer.deviceName ||
        existing.platform != peer.platform ||
        existing.protocolVersion != peer.protocolVersion ||
        existing.ipAddress != peer.ipAddress ||
        existing.httpPort != peer.httpPort ||
        existing.source != peer.source ||
        existing.capabilities.length != peer.capabilities.length ||
        !_listEquals(existing.capabilities, peer.capabilities);

    _devicesById[peer.deviceId] = peer;
    if (changed) {
      _emitDevices();
    }
    return peer;
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Removes peers that have not sent a heartbeat within [_deviceTimeout].
  void pruneExpiredDevices() {
    if (_devicesById.isEmpty) return;

    final cutoff = _now().subtract(_deviceTimeout);
    final expiredIds = <String>[];
    for (final entry in _devicesById.entries) {
      if (entry.value.lastSeen.isBefore(cutoff)) {
        expiredIds.add(entry.key);
      }
    }

    if (expiredIds.isEmpty) return;
    for (final id in expiredIds) {
      _devicesById.remove(id);
    }
    _emitDevices();
  }

  void _emitDevices() {
    if (!_devicesController.isClosed) {
      _devicesController.add(currentDevices);
    }
  }

  Future<void> dispose() async {
    await stop();
    if (!_devicesController.isClosed) {
      await _devicesController.close();
    }
  }
}
