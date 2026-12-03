import 'package:flutter/foundation.dart';
import 'package:simpleshare/features/devices/domain/paired_device.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/shared/models/device_platform.dart';
import 'package:simpleshare/shared/models/discovered_device.dart';

/// Unified connection view of a peer device combining discovery and pairing state.
@immutable
class PeerConnectionRecord {
  const PeerConnectionRecord({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.ipAddress,
    required this.httpPort,
    required this.capabilities,
    required this.status,
    required this.connectionMethod,
    this.isPaired = false,
    this.isNearby = false,
    this.isFavorite = false,
    this.alias,
    this.lastConnectedAt,
    this.lastUsedAt,
    this.lastSeenAt,
    this.requireConfirmation = true,
    this.fastAcceptEnabled = false,
    this.lastError,
  });

  final String deviceId;
  final String deviceName;
  final DevicePlatform platform;
  final String ipAddress;
  final int httpPort;
  final List<String> capabilities;
  final ConnectionStatus status;
  final ConnectionMethod connectionMethod;
  final bool isPaired;
  final bool isNearby;
  final bool isFavorite;
  final String? alias;
  final DateTime? lastConnectedAt;
  final DateTime? lastUsedAt;
  final DateTime? lastSeenAt;
  final bool requireConfirmation;
  final bool fastAcceptEnabled;
  final String? lastError;

  String get displayLabel {
    final trimmed = alias?.trim() ?? '';
    return trimmed.isNotEmpty ? trimmed : deviceName;
  }

  String get endpointLabel => '$ipAddress:$httpPort';

  PeerConnectionRecord copyWith({
    String? deviceName,
    DevicePlatform? platform,
    String? ipAddress,
    int? httpPort,
    List<String>? capabilities,
    ConnectionStatus? status,
    ConnectionMethod? connectionMethod,
    bool? isPaired,
    bool? isNearby,
    bool? isFavorite,
    String? Function()? alias,
    DateTime? Function()? lastConnectedAt,
    DateTime? Function()? lastUsedAt,
    DateTime? Function()? lastSeenAt,
    bool? requireConfirmation,
    bool? fastAcceptEnabled,
    String? Function()? lastError,
  }) {
    return PeerConnectionRecord(
      deviceId: deviceId,
      deviceName: deviceName ?? this.deviceName,
      platform: platform ?? this.platform,
      ipAddress: ipAddress ?? this.ipAddress,
      httpPort: httpPort ?? this.httpPort,
      capabilities: capabilities ?? this.capabilities,
      status: status ?? this.status,
      connectionMethod: connectionMethod ?? this.connectionMethod,
      isPaired: isPaired ?? this.isPaired,
      isNearby: isNearby ?? this.isNearby,
      isFavorite: isFavorite ?? this.isFavorite,
      alias: alias != null ? alias() : this.alias,
      lastConnectedAt: lastConnectedAt != null
          ? lastConnectedAt()
          : this.lastConnectedAt,
      lastUsedAt: lastUsedAt != null ? lastUsedAt() : this.lastUsedAt,
      lastSeenAt: lastSeenAt != null ? lastSeenAt() : this.lastSeenAt,
      requireConfirmation: requireConfirmation ?? this.requireConfirmation,
      fastAcceptEnabled: fastAcceptEnabled ?? this.fastAcceptEnabled,
      lastError: lastError != null ? lastError() : this.lastError,
    );
  }
}

/// Snapshot of an ongoing or recently finished manual/QR pairing attempt.
@immutable
class PairingAttemptState {
  const PairingAttemptState({
    required this.targetLabel,
    required this.method,
    required this.status,
    this.errorMessage,
    this.pairedDeviceId,
  });

  final String targetLabel;
  final ConnectionMethod method;
  final ConnectionStatus status;
  final String? errorMessage;
  final String? pairedDeviceId;
}

/// Central state exposed by [ConnectionManager] to Riverpod and the UI.
@immutable
class ConnectionManagerState {
  const ConnectionManagerState({
    this.peers = const <PeerConnectionRecord>[],
    this.pairedDevices = const <PairedDevice>[],
    this.incomingRequests = const <IncomingConnectionRequest>[],
    this.activeAttempt,
  });

  final List<PeerConnectionRecord> peers;
  final List<PairedDevice> pairedDevices;
  final List<IncomingConnectionRequest> incomingRequests;
  final PairingAttemptState? activeAttempt;

  List<PeerConnectionRecord> get connectedPeers => peers
      .where((p) => p.status == ConnectionStatus.connected)
      .toList(growable: false);

  List<PeerConnectionRecord> get nearbyPeers =>
      peers.where((p) => p.isNearby).toList(growable: false);

  List<PeerConnectionRecord> get favoritePeers =>
      peers.where((p) => p.isFavorite).toList(growable: false);

  List<PeerConnectionRecord> get recentPeers =>
      peers.where((p) => p.lastUsedAt != null).toList(growable: false)
        ..sort((a, b) => b.lastUsedAt!.compareTo(a.lastUsedAt!));

  PeerConnectionRecord? findById(String deviceId) {
    for (final peer in peers) {
      if (peer.deviceId == deviceId) return peer;
    }
    return null;
  }
}

extension DiscoveredToConnection on DiscoveredDevice {
  PeerConnectionRecord toDiscoveredRecord() {
    return PeerConnectionRecord(
      deviceId: deviceId,
      deviceName: deviceName,
      platform: platform,
      ipAddress: ipAddress,
      httpPort: httpPort,
      capabilities: capabilities,
      status: ConnectionStatus.discovered,
      connectionMethod: ConnectionMethod.discovery,
      isNearby: true,
      lastSeenAt: lastSeen,
    );
  }
}
