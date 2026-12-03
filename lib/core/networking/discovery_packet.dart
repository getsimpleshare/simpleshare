import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

/// UDP discovery announcement payload exchanged over the local network.
@immutable
class DiscoveryPacket {
  const DiscoveryPacket({
    required this.type,
    required this.protocolVersion,
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.httpPort,
    required this.capabilities,
  });

  static const String typeHello = 'HELLO';

  final String type;
  final int protocolVersion;
  final String deviceId;
  final String deviceName;
  final DevicePlatform platform;
  final int httpPort;
  final List<String> capabilities;

  factory DiscoveryPacket.helloFromIdentity({
    required DeviceIdentity identity,
    required int httpPort,
  }) {
    return DiscoveryPacket(
      type: typeHello,
      protocolVersion: identity.protocolVersion,
      deviceId: identity.deviceId,
      deviceName: identity.deviceName,
      platform: identity.platform,
      httpPort: httpPort,
      capabilities: List<String>.unmodifiable(identity.capabilities),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'type': type,
      'protocolVersion': protocolVersion,
      'deviceId': deviceId,
      'deviceName': deviceName,
      'platform': platform.wireValue,
      'httpPort': httpPort,
      'capabilities': capabilities,
    };
  }

  List<int> toBytes() => utf8.encode(jsonEncode(toJson()));

  /// Parses and validates a raw UDP payload. Returns `null` when malformed
  /// or unsupported so callers can safely ignore noisy network packets.
  static DiscoveryPacket? tryParse(List<int> bytes) {
    if (bytes.isEmpty) return null;
    try {
      final rawString = utf8.decode(bytes);
      final decoded = jsonDecode(rawString);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return tryParseMap(decoded);
    } on FormatException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Parses and validates a decoded JSON object discovery/register payload.
  static DiscoveryPacket? tryParseMap(Map<String, dynamic> decoded) {
    try {
      final type = decoded['type'];
      if (type is! String || type != typeHello) {
        return null;
      }

      final protocolVersion = decoded['protocolVersion'];
      if (protocolVersion is! int || protocolVersion <= 0) {
        return null;
      }

      final deviceId = decoded['deviceId'];
      if (deviceId is! String || deviceId.trim().isEmpty) {
        return null;
      }

      final deviceName = decoded['deviceName'];
      if (deviceName is! String || deviceName.trim().isEmpty) {
        return null;
      }

      final platformRaw = decoded['platform'];
      if (platformRaw is! String || platformRaw.trim().isEmpty) {
        return null;
      }

      final httpPort = decoded['httpPort'];
      if (httpPort is! int || httpPort < 1 || httpPort > 65535) {
        return null;
      }

      final rawCapabilities = decoded['capabilities'];
      final capabilities = <String>[];
      if (rawCapabilities != null) {
        if (rawCapabilities is! List) {
          return null;
        }
        for (final item in rawCapabilities) {
          if (item is! String) {
            return null;
          }
          final trimmed = item.trim();
          if (trimmed.isNotEmpty) {
            capabilities.add(trimmed);
          }
        }
      }

      return DiscoveryPacket(
        type: type,
        protocolVersion: protocolVersion,
        deviceId: deviceId.trim(),
        deviceName: deviceName.trim(),
        platform: DevicePlatform.fromWireValue(platformRaw),
        httpPort: httpPort,
        capabilities: List<String>.unmodifiable(capabilities),
      );
    } catch (_) {
      return null;
    }
  }
}
