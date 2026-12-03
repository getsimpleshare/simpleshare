import 'package:flutter/foundation.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

/// Persisted metadata and local trust/favorite preferences for a device that
/// has completed pairing.
///
/// Never stores temporary pairing tokens as permanent credentials.
@immutable
class PairedDevice {
  const PairedDevice({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.lastIpAddress,
    required this.lastHttpPort,
    required this.capabilities,
    required this.lastConnectedAt,
    required this.connectionMethod,
    this.isFavorite = false,
    this.alias,
    this.lastUsedAt,
    this.requireConfirmation = true,
    this.fastAcceptEnabled = false,
  });

  final String deviceId;
  final String deviceName;
  final DevicePlatform platform;
  final String lastIpAddress;
  final int lastHttpPort;
  final List<String> capabilities;
  final DateTime lastConnectedAt;
  final ConnectionMethod connectionMethod;
  final bool isFavorite;
  final String? alias;
  final DateTime? lastUsedAt;

  /// Keeping receiver confirmation enabled is the safe default.
  final bool requireConfirmation;

  /// Explicitly opt-in, reversible, and disabled by default.
  final bool fastAcceptEnabled;

  String get displayLabel {
    final trimmed = alias?.trim() ?? '';
    return trimmed.isNotEmpty ? trimmed : deviceName;
  }

  PairedDevice copyWith({
    String? deviceName,
    DevicePlatform? platform,
    String? lastIpAddress,
    int? lastHttpPort,
    List<String>? capabilities,
    DateTime? lastConnectedAt,
    ConnectionMethod? connectionMethod,
    bool? isFavorite,
    String? Function()? alias,
    DateTime? Function()? lastUsedAt,
    bool? requireConfirmation,
    bool? fastAcceptEnabled,
  }) {
    return PairedDevice(
      deviceId: deviceId,
      deviceName: deviceName ?? this.deviceName,
      platform: platform ?? this.platform,
      lastIpAddress: lastIpAddress ?? this.lastIpAddress,
      lastHttpPort: lastHttpPort ?? this.lastHttpPort,
      capabilities: capabilities ?? this.capabilities,
      lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
      connectionMethod: connectionMethod ?? this.connectionMethod,
      isFavorite: isFavorite ?? this.isFavorite,
      alias: alias != null ? alias() : this.alias,
      lastUsedAt: lastUsedAt != null ? lastUsedAt() : this.lastUsedAt,
      requireConfirmation: requireConfirmation ?? this.requireConfirmation,
      fastAcceptEnabled: fastAcceptEnabled ?? this.fastAcceptEnabled,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'deviceId': deviceId,
      'deviceName': deviceName,
      'platform': platform.wireValue,
      'lastIpAddress': lastIpAddress,
      'lastHttpPort': lastHttpPort,
      'capabilities': capabilities,
      'lastConnectedAt': lastConnectedAt.toUtc().toIso8601String(),
      'connectionMethod': connectionMethod.wireValue,
      'isFavorite': isFavorite,
      if (alias != null) 'alias': alias,
      if (lastUsedAt != null)
        'lastUsedAt': lastUsedAt!.toUtc().toIso8601String(),
      'requireConfirmation': requireConfirmation,
      'fastAcceptEnabled': fastAcceptEnabled,
    };
  }

  static PairedDevice? fromJson(Map<String, dynamic> json) {
    final deviceId = json['deviceId'];
    final deviceName = json['deviceName'];
    final platformRaw = json['platform'];
    final lastIpAddress = json['lastIpAddress'];
    final lastHttpPort = json['lastHttpPort'];
    final lastConnectedRaw = json['lastConnectedAt'];

    if (deviceId is! String ||
        deviceId.trim().isEmpty ||
        deviceName is! String ||
        deviceName.trim().isEmpty ||
        platformRaw is! String ||
        lastIpAddress is! String ||
        lastHttpPort is! int ||
        lastConnectedRaw is! String) {
      return null;
    }

    final parsedDate = DateTime.tryParse(lastConnectedRaw);
    if (parsedDate == null) return null;

    final rawCaps = json['capabilities'];
    final capabilities = rawCaps is List
        ? rawCaps.whereType<String>().toList(growable: false)
        : const <String>[];

    final lastUsedRaw = json['lastUsedAt'] as String?;
    final parsedLastUsed = lastUsedRaw == null
        ? null
        : DateTime.tryParse(lastUsedRaw)?.toUtc();
    final rawAlias = json['alias'] as String?;

    return PairedDevice(
      deviceId: deviceId.trim(),
      deviceName: deviceName.trim(),
      platform: DevicePlatform.fromWireValue(platformRaw),
      lastIpAddress: lastIpAddress.trim(),
      lastHttpPort: lastHttpPort,
      capabilities: List<String>.unmodifiable(capabilities),
      lastConnectedAt: parsedDate.toUtc(),
      connectionMethod: ConnectionMethod.fromWireValue(
        json['connectionMethod'] as String?,
      ),
      isFavorite: json['isFavorite'] == true,
      alias: (rawAlias != null && rawAlias.trim().isNotEmpty)
          ? rawAlias.trim()
          : null,
      lastUsedAt: parsedLastUsed,
      requireConfirmation: json['requireConfirmation'] != false,
      fastAcceptEnabled: json['fastAcceptEnabled'] == true,
    );
  }
}
