import 'package:flutter/foundation.dart';

/// Active local SimpleShare Web sharing session hosted by this device.
@immutable
class BrowserShareSession {
  const BrowserShareSession({
    required this.sessionId,
    required this.bootstrapToken,
    required this.accessCode,
    required this.ipAddress,
    required this.port,
    required this.createdAt,
    required this.expiresAt,
    this.revoked = false,
    this.bootstrapConsumed = false,
  });

  final String sessionId;
  final String bootstrapToken;
  final String accessCode;
  final String ipAddress;
  final int port;
  final DateTime createdAt;
  final DateTime expiresAt;
  final bool revoked;
  final bool bootstrapConsumed;

  String get baseUrl => 'http://$ipAddress:$port';
  String get qrShareUrl => '$baseUrl/?token=$bootstrapToken';

  bool isActive(DateTime now) => !revoked && now.isBefore(expiresAt);

  BrowserShareSession copyWith({
    String? ipAddress,
    int? port,
    bool? revoked,
    bool? bootstrapConsumed,
  }) {
    return BrowserShareSession(
      sessionId: sessionId,
      bootstrapToken: bootstrapToken,
      accessCode: accessCode,
      ipAddress: ipAddress ?? this.ipAddress,
      port: port ?? this.port,
      createdAt: createdAt,
      expiresAt: expiresAt,
      revoked: revoked ?? this.revoked,
      bootstrapConsumed: bootstrapConsumed ?? this.bootstrapConsumed,
    );
  }
}

/// Authenticated browser client currently connected to SimpleShare Web.
@immutable
class BrowserClientConnection {
  const BrowserClientConnection({
    required this.clientId,
    required this.clientName,
    required this.remoteIp,
    required this.clientToken,
    required this.csrfToken,
    required this.connectedAt,
    required this.lastSeenAt,
    required this.expiresAt,
    this.isWebSocketConnected = false,
  });

  final String clientId;
  final String clientName;
  final String remoteIp;
  final String clientToken;
  final String csrfToken;
  final DateTime connectedAt;
  final DateTime lastSeenAt;
  final DateTime expiresAt;
  final bool isWebSocketConnected;

  BrowserClientConnection copyWith({
    String? clientName,
    DateTime? lastSeenAt,
    bool? isWebSocketConnected,
  }) {
    return BrowserClientConnection(
      clientId: clientId,
      clientName: clientName ?? this.clientName,
      remoteIp: remoteIp,
      clientToken: clientToken,
      csrfToken: csrfToken,
      connectedAt: connectedAt,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      expiresAt: expiresAt,
      isWebSocketConnected: isWebSocketConnected ?? this.isWebSocketConnected,
    );
  }
}

@immutable
class BrowserSharingState {
  const BrowserSharingState({
    this.session,
    this.clients = const <BrowserClientConnection>[],
  });

  final BrowserShareSession? session;
  final List<BrowserClientConnection> clients;

  bool isSessionActive(DateTime now) => session?.isActive(now) ?? false;
}
