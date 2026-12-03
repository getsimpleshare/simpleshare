import 'package:flutter/foundation.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

/// Persistent identity and capabilities of the local SimpleShare installation.
@immutable
class DeviceIdentity {
  const DeviceIdentity({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.protocolVersion,
    required this.capabilities,
  });

  final String deviceId;
  final String deviceName;
  final DevicePlatform platform;
  final int protocolVersion;
  final List<String> capabilities;

  DeviceIdentity copyWith({
    String? deviceId,
    String? deviceName,
    DevicePlatform? platform,
    int? protocolVersion,
    List<String>? capabilities,
  }) {
    return DeviceIdentity(
      deviceId: deviceId ?? this.deviceId,
      deviceName: deviceName ?? this.deviceName,
      platform: platform ?? this.platform,
      protocolVersion: protocolVersion ?? this.protocolVersion,
      capabilities: capabilities ?? this.capabilities,
    );
  }

  /// Public discovery payload exposed via HTTP and UDP announcements.
  Map<String, dynamic> toPublicJson({required int httpPort}) {
    return <String, dynamic>{
      'protocolVersion': protocolVersion,
      'deviceId': deviceId,
      'deviceName': deviceName,
      'platform': platform.wireValue,
      'httpPort': httpPort,
      'capabilities': capabilities,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DeviceIdentity &&
        other.deviceId == deviceId &&
        other.deviceName == deviceName &&
        other.platform == platform &&
        other.protocolVersion == protocolVersion &&
        listEquals(other.capabilities, capabilities);
  }

  @override
  int get hashCode => Object.hash(
    deviceId,
    deviceName,
    platform,
    protocolVersion,
    Object.hashAll(capabilities),
  );
}
