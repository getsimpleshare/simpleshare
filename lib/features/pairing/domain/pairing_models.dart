import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:simpleshare/core/constants/app_constants.dart';
import 'package:simpleshare/core/security/local_network_policy.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

/// How a device connection was initiated.
enum ConnectionMethod {
  discovery('discovery', 'Nearby Discovery'),
  qr('qr', 'QR Pairing'),
  manual('manual', 'Manual IP');

  const ConnectionMethod(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static ConnectionMethod fromWireValue(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final method in ConnectionMethod.values) {
      if (method.wireValue == normalized) return method;
    }
    return ConnectionMethod.manual;
  }
}

/// Lifecycle states for a peer device managed by [ConnectionManager].
enum ConnectionStatus {
  discovered('Discovered'),
  connecting('Connecting'),
  awaitingApproval('Awaiting Approval'),
  paired('Paired'),
  connected('Connected'),
  disconnected('Disconnected'),
  failed('Failed');

  const ConnectionStatus(this.label);
  final String label;
}

enum QrValidationError {
  malformed,
  unsupportedVersion,
  invalidAddress,
  expired,
  selfDevice,
}

@immutable
class QrParseResult {
  const QrParseResult.valid(this.payload) : error = null;
  const QrParseResult.invalid(this.error) : payload = null;

  final PairingQrPayload? payload;
  final QrValidationError? error;

  bool get isValid => payload != null;
}

/// Validated temporary QR pairing payload.
@immutable
class PairingQrPayload {
  const PairingQrPayload({
    required this.protocolVersion,
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.ip,
    required this.port,
    required this.pairingSessionId,
    required this.pairingToken,
    required this.expiresAt,
  });

  final int protocolVersion;
  final String deviceId;
  final String deviceName;
  final DevicePlatform platform;
  final String ip;
  final int port;
  final String pairingSessionId;
  final String pairingToken;
  final int expiresAt;

  DateTime get expiresAtDateTime =>
      DateTime.fromMillisecondsSinceEpoch(expiresAt, isUtc: true);

  bool isExpired(DateTime now) =>
      now.toUtc().millisecondsSinceEpoch >= expiresAt;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'protocolVersion': protocolVersion,
      'deviceId': deviceId,
      'deviceName': deviceName,
      'platform': platform.wireValue,
      'ip': ip,
      'port': port,
      'pairingSessionId': pairingSessionId,
      'pairingToken': pairingToken,
      'expiresAt': expiresAt,
    };
  }

  String toJsonString() => jsonEncode(toJson());

  static QrParseResult parse(
    String raw, {
    required DateTime now,
    String? selfDeviceId,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return const QrParseResult.invalid(QrValidationError.malformed);
    }

    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map<String, dynamic>) {
        return const QrParseResult.invalid(QrValidationError.malformed);
      }

      final protocolVersion = decoded['protocolVersion'];
      if (protocolVersion is! int) {
        return const QrParseResult.invalid(QrValidationError.malformed);
      }
      if (protocolVersion != AppConstants.protocolVersion) {
        return const QrParseResult.invalid(
          QrValidationError.unsupportedVersion,
        );
      }

      final deviceId = decoded['deviceId'];
      final deviceName = decoded['deviceName'];
      final platformRaw = decoded['platform'];
      final ip = decoded['ip'];
      final port = decoded['port'];
      final sessionId = decoded['pairingSessionId'];
      final token = decoded['pairingToken'];
      final expiresAt = decoded['expiresAt'];

      if (deviceId is! String ||
          deviceId.trim().isEmpty ||
          deviceName is! String ||
          deviceName.trim().isEmpty ||
          platformRaw is! String ||
          platformRaw.trim().isEmpty ||
          sessionId is! String ||
          sessionId.trim().isEmpty ||
          token is! String ||
          token.trim().isEmpty ||
          expiresAt is! int ||
          expiresAt <= 0) {
        return const QrParseResult.invalid(QrValidationError.malformed);
      }

      if (selfDeviceId != null && deviceId.trim() == selfDeviceId) {
        return const QrParseResult.invalid(QrValidationError.selfDevice);
      }

      if (ip is! String || port is! int || port < 1 || port > 65535) {
        return const QrParseResult.invalid(QrValidationError.invalidAddress);
      }

      final parsedIp = InternetAddress.tryParse(ip.trim());
      if (parsedIp == null || !LocalNetworkPolicy.isUsableIpv4(parsedIp)) {
        return const QrParseResult.invalid(QrValidationError.invalidAddress);
      }

      final payload = PairingQrPayload(
        protocolVersion: protocolVersion,
        deviceId: deviceId.trim(),
        deviceName: deviceName.trim(),
        platform: DevicePlatform.fromWireValue(platformRaw),
        ip: parsedIp.address,
        port: port,
        pairingSessionId: sessionId.trim(),
        pairingToken: token.trim(),
        expiresAt: expiresAt,
      );

      if (payload.isExpired(now)) {
        return const QrParseResult.invalid(QrValidationError.expired);
      }

      return QrParseResult.valid(payload);
    } on FormatException {
      return const QrParseResult.invalid(QrValidationError.malformed);
    } catch (_) {
      return const QrParseResult.invalid(QrValidationError.malformed);
    }
  }
}

/// Ephemeral QR session created by the local device for scanning by a peer.
@immutable
class LocalQrSession {
  const LocalQrSession({
    required this.payload,
    required this.createdAt,
    this.consumed = false,
  });

  final PairingQrPayload payload;
  final DateTime createdAt;
  final bool consumed;

  LocalQrSession copyWith({bool? consumed}) {
    return LocalQrSession(
      payload: payload,
      createdAt: createdAt,
      consumed: consumed ?? this.consumed,
    );
  }
}

/// Represents a real incoming pairing request awaiting explicit user approval.
@immutable
class IncomingConnectionRequest {
  const IncomingConnectionRequest({
    required this.handshakeId,
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.remoteIp,
    required this.httpPort,
    required this.connectionMethod,
    required this.receivedAt,
    required this.expiresAt,
  });

  final String handshakeId;
  final String deviceId;
  final String deviceName;
  final DevicePlatform platform;
  final String remoteIp;
  final int httpPort;
  final ConnectionMethod connectionMethod;
  final DateTime receivedAt;
  final DateTime expiresAt;
}
