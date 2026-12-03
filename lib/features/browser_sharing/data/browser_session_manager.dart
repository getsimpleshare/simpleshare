import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/features/browser_sharing/data/browser_security_guard.dart';
import 'package:simpleshare/features/browser_sharing/domain/browser_session.dart';
import 'package:simpleshare/features/pairing/data/pairing_token_generator.dart';
import 'package:simpleshare/shared/models/device_identity.dart';

@immutable
class BrowserAuthResult {
  const BrowserAuthResult.authorized(this.client)
    : statusCode = HttpStatus.ok,
      errorCode = null,
      errorMessage = null;

  const BrowserAuthResult.denied({
    required this.statusCode,
    required this.errorCode,
    required this.errorMessage,
  }) : client = null;

  final BrowserClientConnection? client;
  final int statusCode;
  final String? errorCode;
  final String? errorMessage;

  bool get isAuthorized => client != null;
}

/// Manages the lifecycle, authentication, revocation, and WebSocket events
/// for local SimpleShare Web browser sharing sessions.
class BrowserSessionManager {
  BrowserSessionManager({
    required DeviceIdentity Function() getIdentity,
    PairingTokenGenerator? tokenGenerator,
    Random? random,
    DateTime Function()? now,
    Duration sessionTtl = NetworkConstants.browserSessionTtl,
    int maxClients = NetworkConstants.maxBrowserClients,
  }) : _getIdentity = getIdentity,
       _tokenGenerator = tokenGenerator ?? PairingTokenGenerator(),
       _random = random ?? Random.secure(),
       _now = now ?? DateTime.now,
       _sessionTtl = sessionTtl,
       _maxClients = maxClients;

  final DeviceIdentity Function() _getIdentity;
  final PairingTokenGenerator _tokenGenerator;
  final Random _random;
  final DateTime Function() _now;
  Duration _sessionTtl;
  final int _maxClients;

  Duration get sessionTtl => _sessionTtl;

  void updateSessionTtl(Duration ttl) {
    _sessionTtl = ttl;
  }

  BrowserShareSession? _session;
  final Map<String, BrowserClientConnection> _clientsById =
      <String, BrowserClientConnection>{};
  final Map<String, String> _clientIdByToken = <String, String>{};
  final Map<String, WebSocket> _socketsByClientId = <String, WebSocket>{};

  final StreamController<BrowserSharingState> _stateController =
      StreamController<BrowserSharingState>.broadcast();
  Timer? _expiryTimer;

  Stream<BrowserSharingState> get stateStream => _stateController.stream;
  BrowserSharingState get currentState => _snapshot();

  BrowserShareSession? get activeSession {
    final s = _session;
    if (s == null || !s.isActive(_now())) return null;
    return s;
  }

  /// Starts a new browser sharing session (revoking any previous session).
  Future<BrowserShareSession> startSession({
    required String ipAddress,
    required int port,
  }) async {
    await stopSession();

    final createdAt = _now().toUtc();
    final expiresAt = createdAt.add(_sessionTtl);
    final accessCode = (100000 + _random.nextInt(900000)).toString();

    final session = BrowserShareSession(
      sessionId: _tokenGenerator.generateSessionId(),
      bootstrapToken: _tokenGenerator.generateToken(byteLength: 24),
      accessCode: accessCode,
      ipAddress: ipAddress,
      port: port,
      createdAt: createdAt,
      expiresAt: expiresAt,
    );

    _session = session;
    _expiryTimer = Timer(_sessionTtl, () {
      unawaited(stopSession(reason: 'Browser session expired.'));
    });

    _emitState();
    return session;
  }

  void updateSessionIp(String ipAddress) {
    final current = activeSession;
    if (current == null) return;
    _session = current.copyWith(ipAddress: ipAddress);
    _emitState();
  }

  /// Revokes the active session, invalidates all browser tokens, and closes
  /// connected WebSockets cleanly.
  Future<void> stopSession({
    String reason = 'Host ended the browser sharing session.',
  }) async {
    _expiryTimer?.cancel();
    _expiryTimer = null;

    final current = _session;
    if (current != null && !current.revoked) {
      _session = current.copyWith(revoked: true);
    }

    await _broadcastControlEvent(<String, dynamic>{
      'type': 'session_ended',
      'reason': reason,
    });

    for (final socket in _socketsByClientId.values.toList()) {
      try {
        await socket.close(4401, reason);
      } catch (_) {}
    }
    _socketsByClientId.clear();
    _clientsById.clear();
    _clientIdByToken.clear();
    _emitState();
  }

  /// Authenticates a browser client via single-use QR `bootstrapToken`, manual
  /// 6-digit `accessCode`, or existing valid `clientToken` on page refresh.
  ({int statusCode, Map<String, dynamic> body}) connectClient({
    required Map<String, dynamic> body,
    required String remoteIp,
    String? userAgent,
  }) {
    final session = _session;
    final nowTime = _now();
    if (session == null || session.revoked) {
      return (
        statusCode: HttpStatus.forbidden,
        body: <String, dynamic>{
          'errorCode': 'SESSION_NOT_ACTIVE',
          'error': 'Browser sharing is not currently active on this device.',
        },
      );
    }
    if (!session.isActive(nowTime)) {
      return (
        statusCode: HttpStatus.gone,
        body: <String, dynamic>{
          'errorCode': 'SESSION_EXPIRED',
          'error': 'This browser sharing session has expired.',
        },
      );
    }

    // Resume an already-connected client on browser refresh.
    final resumeToken = (body['clientToken'] as String?)?.trim();
    if (resumeToken != null && resumeToken.isNotEmpty) {
      final existingId = _findClientIdByToken(resumeToken);
      if (existingId != null) {
        final existing = _clientsById[existingId]!;
        if (nowTime.isBefore(existing.expiresAt)) {
          final updated = existing.copyWith(lastSeenAt: nowTime);
          _clientsById[existingId] = updated;
          _emitState();
          return (
            statusCode: HttpStatus.ok,
            body: _clientSuccessBody(updated, session),
          );
        }
      }
      return (
        statusCode: HttpStatus.unauthorized,
        body: <String, dynamic>{
          'errorCode': 'INVALID_CLIENT_SESSION',
          'error':
              'Browser session expired or was revoked. Reconnect from the host.',
        },
      );
    }

    if (_clientsById.length >= _maxClients) {
      return (
        statusCode: HttpStatus.tooManyRequests,
        body: <String, dynamic>{
          'errorCode': 'TOO_MANY_CLIENTS',
          'error': 'Maximum simultaneous browser connections reached.',
        },
      );
    }

    final bootstrapToken = (body['bootstrapToken'] as String?)?.trim();
    final accessCode = (body['accessCode'] as String?)?.trim();

    var authenticated = false;
    if (bootstrapToken != null && bootstrapToken.isNotEmpty) {
      if (!PairingTokenGenerator.constantTimeEquals(
        session.bootstrapToken,
        bootstrapToken,
      )) {
        return (
          statusCode: HttpStatus.unauthorized,
          body: <String, dynamic>{
            'errorCode': 'INVALID_BOOTSTRAP_TOKEN',
            'error': 'Invalid QR session token.',
          },
        );
      }
      if (session.bootstrapConsumed) {
        return (
          statusCode: HttpStatus.conflict,
          body: <String, dynamic>{
            'errorCode': 'BOOTSTRAP_TOKEN_USED',
            'error':
                'This QR link was already used. Enter the 6-digit code or generate a new QR code.',
          },
        );
      }
      _session = session.copyWith(bootstrapConsumed: true);
      authenticated = true;
    } else if (accessCode != null && accessCode.isNotEmpty) {
      if (!PairingTokenGenerator.constantTimeEquals(
        session.accessCode,
        accessCode,
      )) {
        return (
          statusCode: HttpStatus.unauthorized,
          body: <String, dynamic>{
            'errorCode': 'INVALID_ACCESS_CODE',
            'error': 'Incorrect 6-digit pairing code.',
          },
        );
      }
      authenticated = true;
    }

    if (!authenticated) {
      return (
        statusCode: HttpStatus.unauthorized,
        body: <String, dynamic>{
          'errorCode': 'AUTH_REQUIRED',
          'error':
              'Scan the SimpleShare QR code or enter the 6-digit pairing code.',
        },
      );
    }

    final customName = (body['clientName'] as String?)?.trim();
    final clientLabel = (customName != null && customName.isNotEmpty)
        ? customName
        : BrowserSecurityGuard.deriveClientLabel(userAgent);

    final clientId = _tokenGenerator.generateSessionId();
    final clientToken = _tokenGenerator.generateToken(byteLength: 24);
    final csrfToken = _tokenGenerator.generateToken(byteLength: 16);

    final client = BrowserClientConnection(
      clientId: clientId,
      clientName: clientLabel,
      remoteIp: remoteIp,
      clientToken: clientToken,
      csrfToken: csrfToken,
      connectedAt: nowTime,
      lastSeenAt: nowTime,
      expiresAt: session.expiresAt,
    );

    _clientsById[clientId] = client;
    _clientIdByToken[clientToken] = clientId;
    _emitState();

    return (
      statusCode: HttpStatus.ok,
      body: _clientSuccessBody(client, _session!),
    );
  }

  Map<String, dynamic> _clientSuccessBody(
    BrowserClientConnection client,
    BrowserShareSession session,
  ) {
    final host = _getIdentity();
    return <String, dynamic>{
      'clientId': client.clientId,
      'clientName': client.clientName,
      'clientToken': client.clientToken,
      'csrfToken': client.csrfToken,
      'sessionId': session.sessionId,
      'expiresAt': session.expiresAt.toUtc().millisecondsSinceEpoch,
      'host': <String, dynamic>{
        'deviceId': host.deviceId,
        'deviceName': host.deviceName,
        'platform': host.platform.wireValue,
        'protocolVersion': host.protocolVersion,
      },
    };
  }

  BrowserAuthResult authorizeRequest(
    HttpRequest request, {
    bool requireCsrf = true,
  }) {
    final session = _session;
    final nowTime = _now();
    if (session == null || session.revoked) {
      return const BrowserAuthResult.denied(
        statusCode: HttpStatus.forbidden,
        errorCode: 'SESSION_REVOKED',
        errorMessage: 'Browser sharing session is not active.',
      );
    }
    if (!session.isActive(nowTime)) {
      return const BrowserAuthResult.denied(
        statusCode: HttpStatus.gone,
        errorCode: 'SESSION_EXPIRED',
        errorMessage: 'Browser sharing session expired.',
      );
    }

    final authHeader = request.headers.value(HttpHeaders.authorizationHeader);
    final queryToken = request.uri.queryParameters['token'];
    String? bearer;
    if (authHeader != null && authHeader.startsWith('Bearer ')) {
      bearer = authHeader.substring(7).trim();
    } else if (queryToken != null && queryToken.isNotEmpty) {
      // Query token is permitted for native browser `<a download>` and WebSocket upgrades.
      bearer = queryToken.trim();
    }

    if (bearer == null || bearer.isEmpty) {
      return const BrowserAuthResult.denied(
        statusCode: HttpStatus.unauthorized,
        errorCode: 'UNAUTHORIZED',
        errorMessage: 'Browser authentication required.',
      );
    }

    final clientId = _findClientIdByToken(bearer);
    if (clientId == null) {
      return const BrowserAuthResult.denied(
        statusCode: HttpStatus.unauthorized,
        errorCode: 'INVALID_CLIENT_TOKEN',
        errorMessage: 'Invalid or revoked browser session.',
      );
    }

    final client = _clientsById[clientId]!;
    if (!nowTime.isBefore(client.expiresAt)) {
      return const BrowserAuthResult.denied(
        statusCode: HttpStatus.gone,
        errorCode: 'SESSION_EXPIRED',
        errorMessage: 'Browser session expired.',
      );
    }

    if (requireCsrf) {
      final csrf = request.headers.value('X-SimpleShare-CSRF')?.trim() ?? '';
      if (!PairingTokenGenerator.constantTimeEquals(client.csrfToken, csrf)) {
        return const BrowserAuthResult.denied(
          statusCode: HttpStatus.forbidden,
          errorCode: 'INVALID_CSRF_TOKEN',
          errorMessage: 'Missing or invalid CSRF token.',
        );
      }
    }

    _clientsById[clientId] = client.copyWith(lastSeenAt: nowTime);
    return BrowserAuthResult.authorized(_clientsById[clientId]!);
  }

  Future<void> disconnectClient(String clientId) async {
    final client = _clientsById.remove(clientId);
    if (client != null) {
      _clientIdByToken.remove(client.clientToken);
    }
    final socket = _socketsByClientId.remove(clientId);
    if (socket != null) {
      try {
        await socket.close(1000, 'Disconnected');
      } catch (_) {}
    }
    _emitState();
  }

  void attachWebSocket(String clientId, WebSocket socket) {
    final previous = _socketsByClientId.remove(clientId);
    if (previous != null) {
      unawaited(previous.close(1000, 'Replaced by newer tab connection'));
    }

    _socketsByClientId[clientId] = socket;
    final client = _clientsById[clientId];
    if (client != null) {
      _clientsById[clientId] = client.copyWith(
        isWebSocketConnected: true,
        lastSeenAt: _now(),
      );
      _emitState();
    }

    socket.listen(
      (message) {
        if (message is String && message == 'ping') {
          try {
            socket.add(jsonEncode(<String, dynamic>{'type': 'pong'}));
          } catch (_) {}
        }
      },
      onDone: () {
        if (_socketsByClientId[clientId] == socket) {
          _socketsByClientId.remove(clientId);
          final current = _clientsById[clientId];
          if (current != null) {
            _clientsById[clientId] = current.copyWith(
              isWebSocketConnected: false,
            );
            _emitState();
          }
        }
      },
      onError: (_) {},
      cancelOnError: false,
    );
  }

  void sendEventToClient(String clientId, Map<String, dynamic> event) {
    final socket = _socketsByClientId[clientId];
    if (socket == null) return;
    try {
      socket.add(jsonEncode(event));
    } catch (_) {}
  }

  void broadcastEvent(Map<String, dynamic> event) {
    final encoded = jsonEncode(event);
    for (final socket in _socketsByClientId.values.toList()) {
      try {
        socket.add(encoded);
      } catch (_) {}
    }
  }

  Future<void> _broadcastControlEvent(Map<String, dynamic> event) async {
    final encoded = jsonEncode(event);
    for (final socket in _socketsByClientId.values.toList()) {
      try {
        socket.add(encoded);
      } catch (_) {}
    }
  }

  BrowserClientConnection? findClientById(String clientId) =>
      _clientsById[clientId];

  String? _findClientIdByToken(String token) {
    for (final entry in _clientIdByToken.entries) {
      if (PairingTokenGenerator.constantTimeEquals(entry.key, token)) {
        return entry.value;
      }
    }
    return null;
  }

  BrowserSharingState _snapshot() {
    final s = activeSession;
    final clients = s == null
        ? const <BrowserClientConnection>[]
        : List<BrowserClientConnection>.unmodifiable(_clientsById.values);
    return BrowserSharingState(session: s, clients: clients);
  }

  void _emitState() {
    if (!_stateController.isClosed) {
      _stateController.add(_snapshot());
    }
  }

  Future<void> dispose() async {
    await stopSession(reason: 'Host shut down.');
    if (!_stateController.isClosed) {
      await _stateController.close();
    }
  }
}
