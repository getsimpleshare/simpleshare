import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:simpleshare/core/constants/app_constants.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/security/local_network_policy.dart';
import 'package:simpleshare/features/pairing/data/pairing_token_generator.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

/// Structured result returned by [PairingSessionManager] for HTTP responses.
@immutable
class PairingEndpointResult {
  const PairingEndpointResult({required this.statusCode, required this.body});

  final int statusCode;
  final Map<String, dynamic> body;
}

enum _HandshakeStatus {
  awaitingApproval,
  approved,
  declined,
  completed,
  expired,
}

class _PendingHandshake {
  _PendingHandshake({required this.request, required this.capabilities});

  final IncomingConnectionRequest request;
  final List<String> capabilities;
  final Completer<_HandshakeStatus> decisionCompleter =
      Completer<_HandshakeStatus>();

  _HandshakeStatus status = _HandshakeStatus.awaitingApproval;
  String? approvalToken;
  bool approvalTokenConsumed = false;
  Timer? expiryTimer;
}

typedef PeerPairedCallback =
    Future<void> Function(
      IncomingConnectionRequest request,
      List<String> capabilities,
    );
typedef PeerDisconnectedCallback = Future<void> Function(String deviceId);

/// Manages QR pairing sessions and inbound multi-step HTTP pairing handshakes.
class PairingSessionManager {
  PairingSessionManager({
    required DeviceIdentity Function() getIdentity,
    required int Function() getHttpPort,
    PairingTokenGenerator? tokenGenerator,
    DateTime Function()? now,
    Duration approvalTimeout = NetworkConstants.pairingApprovalTimeout,
    Duration confirmWaitTimeout = NetworkConstants.confirmWaitTimeout,
    PeerPairedCallback? onPeerPaired,
    PeerDisconnectedCallback? onPeerDisconnected,
  }) : _getIdentity = getIdentity,
       _getHttpPort = getHttpPort,
       _tokenGenerator = tokenGenerator ?? PairingTokenGenerator(),
       _now = now ?? DateTime.now,
       _approvalTimeout = approvalTimeout,
       _confirmWaitTimeout = confirmWaitTimeout,
       _onPeerPaired = onPeerPaired,
       _onPeerDisconnected = onPeerDisconnected;

  final DeviceIdentity Function() _getIdentity;
  final int Function() _getHttpPort;
  final PairingTokenGenerator _tokenGenerator;
  final DateTime Function() _now;
  final Duration _approvalTimeout;
  final Duration _confirmWaitTimeout;

  PeerPairedCallback? _onPeerPaired;
  PeerDisconnectedCallback? _onPeerDisconnected;

  void attachCallbacks({
    PeerPairedCallback? onPeerPaired,
    PeerDisconnectedCallback? onPeerDisconnected,
  }) {
    _onPeerPaired = onPeerPaired;
    _onPeerDisconnected = onPeerDisconnected;
  }

  final Map<String, LocalQrSession> _qrSessions = <String, LocalQrSession>{};
  final Map<String, _PendingHandshake> _handshakes =
      <String, _PendingHandshake>{};
  final StreamController<List<IncomingConnectionRequest>> _incomingController =
      StreamController<List<IncomingConnectionRequest>>.broadcast();

  Stream<List<IncomingConnectionRequest>> get incomingRequestsStream =>
      _incomingController.stream;

  List<IncomingConnectionRequest> get pendingIncomingRequests {
    final currentTime = _now();
    final active =
        _handshakes.values
            .where(
              (entry) =>
                  entry.status == _HandshakeStatus.awaitingApproval &&
                  !currentTime.isAfter(entry.request.expiresAt),
            )
            .map((entry) => entry.request)
            .toList()
          ..sort((a, b) => a.receivedAt.compareTo(b.receivedAt));
    return List<IncomingConnectionRequest>.unmodifiable(active);
  }

  /// Creates a fresh single-use, expiring QR pairing session for this device.
  LocalQrSession createQrSession({
    required String ipAddress,
    required int port,
    Duration ttl = NetworkConstants.qrPairingTtl,
  }) {
    final parsedIp = InternetAddress.tryParse(ipAddress.trim());
    if (parsedIp == null || !LocalNetworkPolicy.isUsableIpv4(parsedIp)) {
      throw ArgumentError.value(
        ipAddress,
        'ipAddress',
        'A usable local IPv4 address is required for QR pairing.',
      );
    }
    if (port < 1 || port > 65535) {
      throw ArgumentError.value(port, 'port', 'Invalid HTTP port.');
    }

    _pruneExpiredQrSessions();

    final identity = _getIdentity();
    final createdAt = _now().toUtc();
    final expiresAt = createdAt.add(ttl).millisecondsSinceEpoch;
    final payload = PairingQrPayload(
      protocolVersion: identity.protocolVersion,
      deviceId: identity.deviceId,
      deviceName: identity.deviceName,
      platform: identity.platform,
      ip: parsedIp.address,
      port: port,
      pairingSessionId: _tokenGenerator.generateSessionId(),
      pairingToken: _tokenGenerator.generateToken(),
      expiresAt: expiresAt,
    );

    final session = LocalQrSession(payload: payload, createdAt: createdAt);
    _qrSessions[payload.pairingSessionId] = session;
    return session;
  }

  /// Step 1: Handles `POST /api/v1/pair`.
  PairingEndpointResult initiateInboundPairing({
    required Map<String, dynamic> body,
    required InternetAddress remoteAddress,
  }) {
    final protocolVersion = body['protocolVersion'];
    if (protocolVersion is! int ||
        protocolVersion != AppConstants.protocolVersion) {
      return _errorResult(
        HttpStatus.badRequest,
        'UNSUPPORTED_PROTOCOL',
        'Unsupported or missing protocolVersion.',
      );
    }

    final deviceId = body['deviceId'];
    final deviceName = body['deviceName'];
    final platformRaw = body['platform'];
    final httpPort = body['httpPort'];

    if (deviceId is! String ||
        deviceId.trim().isEmpty ||
        deviceName is! String ||
        deviceName.trim().isEmpty ||
        platformRaw is! String ||
        httpPort is! int ||
        httpPort < 1 ||
        httpPort > 65535) {
      return _errorResult(
        HttpStatus.badRequest,
        'INVALID_PAIR_REQUEST',
        'Missing or invalid peer device identity fields.',
      );
    }

    final trimmedDeviceId = deviceId.trim();
    final selfIdentity = _getIdentity();
    if (trimmedDeviceId == selfIdentity.deviceId) {
      return _errorResult(
        HttpStatus.badRequest,
        'SELF_PAIRING_NOT_ALLOWED',
        'A device cannot pair with itself.',
      );
    }

    final method = ConnectionMethod.fromWireValue(
      body['connectionMethod'] as String?,
    );
    final sessionId = body['pairingSessionId'] as String?;
    final pairingToken = body['pairingToken'] as String?;

    if (method == ConnectionMethod.qr ||
        (sessionId != null && sessionId.trim().isNotEmpty)) {
      if (sessionId == null ||
          sessionId.trim().isEmpty ||
          pairingToken == null ||
          pairingToken.trim().isEmpty) {
        return _errorResult(
          HttpStatus.unauthorized,
          'MISSING_PAIRING_TOKEN',
          'A valid pairingSessionId and pairingToken are required.',
        );
      }

      final tokenValidation = _validateAndConsumeQrToken(
        sessionId: sessionId.trim(),
        token: pairingToken.trim(),
      );
      if (tokenValidation != null) {
        return tokenValidation;
      }
    }

    _pruneExpiredHandshakes();

    // Prevent simultaneous duplicate handshakes from the same peer.
    final alreadyPending = _handshakes.values.any(
      (entry) =>
          entry.request.deviceId == trimmedDeviceId &&
          entry.status == _HandshakeStatus.awaitingApproval,
    );
    if (alreadyPending) {
      return _errorResult(
        HttpStatus.conflict,
        'PAIRING_ALREADY_IN_PROGRESS',
        'A pairing request from this device is already awaiting approval.',
      );
    }

    final rawCaps = body['capabilities'];
    final capabilities = <String>[];
    if (rawCaps is List) {
      for (final cap in rawCaps) {
        if (cap is String && cap.trim().isNotEmpty) {
          capabilities.add(cap.trim());
        }
      }
    }

    final nowTime = _now();
    final expiresAt = nowTime.add(_approvalTimeout);
    final handshakeId = _tokenGenerator.generateSessionId();

    final request = IncomingConnectionRequest(
      handshakeId: handshakeId,
      deviceId: trimmedDeviceId,
      deviceName: deviceName.trim(),
      platform: DevicePlatform.fromWireValue(platformRaw),
      remoteIp: remoteAddress.address,
      httpPort: httpPort,
      connectionMethod: method,
      receivedAt: nowTime,
      expiresAt: expiresAt,
    );

    final pending = _PendingHandshake(
      request: request,
      capabilities: List<String>.unmodifiable(capabilities),
    );
    pending.expiryTimer = Timer(_approvalTimeout, () {
      _expireHandshake(handshakeId);
    });

    _handshakes[handshakeId] = pending;
    _emitIncomingRequests();

    return PairingEndpointResult(
      statusCode: HttpStatus.accepted,
      body: <String, dynamic>{
        'handshakeId': handshakeId,
        'status': 'awaitingApproval',
        'expiresAt': expiresAt.toUtc().millisecondsSinceEpoch,
      },
    );
  }

  /// Step 2: Handles `POST /api/v1/pair/confirm`.
  ///
  /// Waits briefly for the local user to accept or decline before returning
  /// `awaitingApproval` so clients never hold unbounded sockets.
  Future<PairingEndpointResult> awaitOrCheckConfirmation({
    required Map<String, dynamic> body,
  }) async {
    final handshakeId = body['handshakeId'];
    final deviceId = body['deviceId'];
    if (handshakeId is! String ||
        handshakeId.trim().isEmpty ||
        deviceId is! String ||
        deviceId.trim().isEmpty) {
      return _errorResult(
        HttpStatus.badRequest,
        'INVALID_CONFIRM_REQUEST',
        'handshakeId and deviceId are required.',
      );
    }

    final entry = _handshakes[handshakeId.trim()];
    if (entry == null || entry.request.deviceId != deviceId.trim()) {
      return _errorResult(
        HttpStatus.notFound,
        'HANDSHAKE_NOT_FOUND',
        'No active pairing handshake found.',
      );
    }

    if (_now().isAfter(entry.request.expiresAt) &&
        entry.status == _HandshakeStatus.awaitingApproval) {
      _expireHandshake(entry.request.handshakeId);
    }

    if (entry.status == _HandshakeStatus.awaitingApproval) {
      try {
        await entry.decisionCompleter.future.timeout(_confirmWaitTimeout);
      } on TimeoutException {
        if (entry.status == _HandshakeStatus.awaitingApproval) {
          return PairingEndpointResult(
            statusCode: HttpStatus.accepted,
            body: <String, dynamic>{
              'handshakeId': entry.request.handshakeId,
              'status': 'awaitingApproval',
            },
          );
        }
      }
    }

    switch (entry.status) {
      case _HandshakeStatus.approved:
        final selfIdentity = _getIdentity();
        return PairingEndpointResult(
          statusCode: HttpStatus.ok,
          body: <String, dynamic>{
            'handshakeId': entry.request.handshakeId,
            'status': 'approved',
            'approvalToken': entry.approvalToken,
            'deviceId': selfIdentity.deviceId,
            'deviceName': selfIdentity.deviceName,
            'platform': selfIdentity.platform.wireValue,
            'httpPort': _getHttpPort(),
            'capabilities': selfIdentity.capabilities,
          },
        );
      case _HandshakeStatus.declined:
        _removeHandshake(entry.request.handshakeId);
        return _errorResult(
          HttpStatus.forbidden,
          'PAIRING_DECLINED',
          'Connection request was declined.',
        );
      case _HandshakeStatus.expired:
        _removeHandshake(entry.request.handshakeId);
        return _errorResult(
          HttpStatus.requestTimeout,
          'PAIRING_EXPIRED',
          'Connection request expired before approval.',
        );
      case _HandshakeStatus.completed:
        return _errorResult(
          HttpStatus.conflict,
          'PAIRING_ALREADY_COMPLETED',
          'This pairing handshake has already completed.',
        );
      case _HandshakeStatus.awaitingApproval:
        return PairingEndpointResult(
          statusCode: HttpStatus.accepted,
          body: <String, dynamic>{
            'handshakeId': entry.request.handshakeId,
            'status': 'awaitingApproval',
          },
        );
    }
  }

  /// Step 3: Handles `POST /api/v1/pair/complete` with single-use token check.
  Future<PairingEndpointResult> completeInboundPairing({
    required Map<String, dynamic> body,
  }) async {
    final handshakeId = body['handshakeId'];
    final deviceId = body['deviceId'];
    final approvalToken = body['approvalToken'];

    if (handshakeId is! String ||
        handshakeId.trim().isEmpty ||
        deviceId is! String ||
        deviceId.trim().isEmpty ||
        approvalToken is! String ||
        approvalToken.trim().isEmpty) {
      return _errorResult(
        HttpStatus.badRequest,
        'INVALID_COMPLETE_REQUEST',
        'handshakeId, deviceId, and approvalToken are required.',
      );
    }

    final entry = _handshakes[handshakeId.trim()];
    if (entry == null || entry.request.deviceId != deviceId.trim()) {
      return _errorResult(
        HttpStatus.notFound,
        'HANDSHAKE_NOT_FOUND',
        'Pairing handshake not found.',
      );
    }

    if (entry.status == _HandshakeStatus.completed ||
        entry.approvalTokenConsumed) {
      return _errorResult(
        HttpStatus.conflict,
        'APPROVAL_TOKEN_REPLAYED',
        'This approval token has already been used.',
      );
    }

    if (entry.status != _HandshakeStatus.approved ||
        entry.approvalToken == null) {
      return _errorResult(
        HttpStatus.forbidden,
        'HANDSHAKE_NOT_APPROVED',
        'Pairing handshake has not been approved.',
      );
    }

    if (_now().isAfter(entry.request.expiresAt)) {
      _expireHandshake(entry.request.handshakeId);
      return _errorResult(
        HttpStatus.requestTimeout,
        'PAIRING_EXPIRED',
        'Pairing approval expired before completion.',
      );
    }

    if (!PairingTokenGenerator.constantTimeEquals(
      entry.approvalToken!,
      approvalToken.trim(),
    )) {
      return _errorResult(
        HttpStatus.unauthorized,
        'INVALID_APPROVAL_TOKEN',
        'Invalid approval token.',
      );
    }

    // Enforce single-use before notifying listeners.
    entry.approvalTokenConsumed = true;
    entry.approvalToken = null;
    entry.status = _HandshakeStatus.completed;
    entry.expiryTimer?.cancel();
    entry.expiryTimer = null;

    await _onPeerPaired?.call(entry.request, entry.capabilities);

    return PairingEndpointResult(
      statusCode: HttpStatus.ok,
      body: <String, dynamic>{
        'status': 'connected',
        'handshakeId': entry.request.handshakeId,
      },
    );
  }

  Future<PairingEndpointResult> handleInboundDisconnect({
    required Map<String, dynamic> body,
  }) async {
    final deviceId = body['deviceId'];
    if (deviceId is! String || deviceId.trim().isEmpty) {
      return _errorResult(
        HttpStatus.badRequest,
        'INVALID_DISCONNECT_REQUEST',
        'deviceId is required.',
      );
    }

    final trimmed = deviceId.trim();
    final idsToRemove = _handshakes.entries
        .where((e) => e.value.request.deviceId == trimmed)
        .map((e) => e.key)
        .toList();
    for (final id in idsToRemove) {
      _removeHandshake(id);
    }

    await _onPeerDisconnected?.call(trimmed);
    return const PairingEndpointResult(
      statusCode: HttpStatus.ok,
      body: <String, dynamic>{'status': 'disconnected'},
    );
  }

  /// Receiver explicitly accepts a pending incoming connection request.
  void acceptRequest(String handshakeId) {
    final entry = _handshakes[handshakeId];
    if (entry == null || entry.status != _HandshakeStatus.awaitingApproval) {
      return;
    }

    if (_now().isAfter(entry.request.expiresAt)) {
      _expireHandshake(handshakeId);
      return;
    }

    entry.approvalToken = _tokenGenerator.generateToken();
    entry.status = _HandshakeStatus.approved;
    if (!entry.decisionCompleter.isCompleted) {
      entry.decisionCompleter.complete(_HandshakeStatus.approved);
    }
    _emitIncomingRequests();
  }

  /// Receiver explicitly declines a pending incoming connection request.
  void declineRequest(String handshakeId) {
    final entry = _handshakes[handshakeId];
    if (entry == null || entry.status != _HandshakeStatus.awaitingApproval) {
      return;
    }

    entry.expiryTimer?.cancel();
    entry.expiryTimer = null;
    entry.status = _HandshakeStatus.declined;
    if (!entry.decisionCompleter.isCompleted) {
      entry.decisionCompleter.complete(_HandshakeStatus.declined);
    }
    _emitIncomingRequests();
  }

  PairingEndpointResult? _validateAndConsumeQrToken({
    required String sessionId,
    required String token,
  }) {
    final session = _qrSessions[sessionId];
    if (session == null) {
      return _errorResult(
        HttpStatus.unauthorized,
        'INVALID_PAIRING_SESSION',
        'QR pairing session is invalid or no longer active.',
      );
    }
    if (session.consumed) {
      return _errorResult(
        HttpStatus.conflict,
        'PAIRING_TOKEN_USED',
        'This QR pairing session has already been used.',
      );
    }
    if (session.payload.isExpired(_now())) {
      _qrSessions.remove(sessionId);
      return _errorResult(
        HttpStatus.gone,
        'PAIRING_TOKEN_EXPIRED',
        'This QR code has expired. Generate a new QR code and try again.',
      );
    }
    if (!PairingTokenGenerator.constantTimeEquals(
      session.payload.pairingToken,
      token,
    )) {
      return _errorResult(
        HttpStatus.unauthorized,
        'INVALID_PAIRING_TOKEN',
        'Pairing token verification failed.',
      );
    }

    // Consume immediately for strict single-use behavior.
    _qrSessions[sessionId] = session.copyWith(consumed: true);
    return null;
  }

  void _expireHandshake(String handshakeId) {
    final entry = _handshakes[handshakeId];
    if (entry == null) return;
    entry.expiryTimer?.cancel();
    entry.expiryTimer = null;
    if (entry.status == _HandshakeStatus.awaitingApproval ||
        entry.status == _HandshakeStatus.approved) {
      entry.status = _HandshakeStatus.expired;
      entry.approvalToken = null;
      if (!entry.decisionCompleter.isCompleted) {
        entry.decisionCompleter.complete(_HandshakeStatus.expired);
      }
      _emitIncomingRequests();
    }
  }

  void _removeHandshake(String handshakeId) {
    final entry = _handshakes.remove(handshakeId);
    entry?.expiryTimer?.cancel();
    _emitIncomingRequests();
  }

  void _pruneExpiredQrSessions() {
    final nowTime = _now();
    _qrSessions.removeWhere((_, session) => session.payload.isExpired(nowTime));
  }

  void _pruneExpiredHandshakes() {
    final nowTime = _now();
    final expiredIds = _handshakes.entries
        .where((e) => nowTime.isAfter(e.value.request.expiresAt))
        .map((e) => e.key)
        .toList();
    for (final id in expiredIds) {
      _expireHandshake(id);
      _handshakes.remove(id);
    }
  }

  void _emitIncomingRequests() {
    if (!_incomingController.isClosed) {
      _incomingController.add(pendingIncomingRequests);
    }
  }

  PairingEndpointResult _errorResult(
    int statusCode,
    String errorCode,
    String message,
  ) {
    return PairingEndpointResult(
      statusCode: statusCode,
      body: <String, dynamic>{'errorCode': errorCode, 'error': message},
    );
  }

  Future<void> dispose() async {
    for (final entry in _handshakes.values) {
      entry.expiryTimer?.cancel();
      if (!entry.decisionCompleter.isCompleted) {
        entry.decisionCompleter.complete(_HandshakeStatus.expired);
      }
    }
    _handshakes.clear();
    _qrSessions.clear();
    if (!_incomingController.isClosed) {
      await _incomingController.close();
    }
  }
}
