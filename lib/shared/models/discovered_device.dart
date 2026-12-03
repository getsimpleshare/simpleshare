import 'package:flutter/foundation.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

/// How a peer device was discovered on the local network.
enum DiscoverySource {
  multicast('multicast'),
  broadcast('broadcast'),
  httpRegister('http_register'),
  manual('manual');

  const DiscoverySource(this.wireValue);
  final String wireValue;
}

/// Represents an active peer discovered on the local network.
@immutable
class DiscoveredDevice {
  const DiscoveredDevice({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.protocolVersion,
    required this.ipAddress,
    required this.httpPort,
    required this.capabilities,
    required this.lastSeen,
    this.source = DiscoverySource.multicast,
  });

  final String deviceId;
  final String deviceName;
  final DevicePlatform platform;
  final int protocolVersion;
  final String ipAddress;
  final int httpPort;
  final List<String> capabilities;
  final DateTime lastSeen;
  final DiscoverySource source;

  String get baseUrl => 'http://$ipAddress:$httpPort';

  DiscoveredDevice copyWith({
    String? deviceId,
    String? deviceName,
    DevicePlatform? platform,
    int? protocolVersion,
    String? ipAddress,
    int? httpPort,
    List<String>? capabilities,
    DateTime? lastSeen,
    DiscoverySource? source,
  }) {
    return DiscoveredDevice(
      deviceId: deviceId ?? this.deviceId,
      deviceName: deviceName ?? this.deviceName,
      platform: platform ?? this.platform,
      protocolVersion: protocolVersion ?? this.protocolVersion,
      ipAddress: ipAddress ?? this.ipAddress,
      httpPort: httpPort ?? this.httpPort,
      capabilities: capabilities ?? this.capabilities,
      lastSeen: lastSeen ?? this.lastSeen,
      source: source ?? this.source,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DiscoveredDevice &&
        other.deviceId == deviceId &&
        other.deviceName == deviceName &&
        other.platform == platform &&
        other.protocolVersion == protocolVersion &&
        other.ipAddress == ipAddress &&
        other.httpPort == httpPort &&
        listEquals(other.capabilities, capabilities) &&
        other.lastSeen == lastSeen &&
        other.source == source;
  }

  @override
  int get hashCode => Object.hash(
    deviceId,
    deviceName,
    platform,
    protocolVersion,
    ipAddress,
    httpPort,
    Object.hashAll(capabilities),
    lastSeen,
    source,
  );
}
