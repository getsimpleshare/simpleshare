import 'package:flutter/foundation.dart';

/// Broad classification of a local IPv4 network interface.
enum NetworkConnectionKind {
  wifi('Wi-Fi'),
  ethernet('Ethernet'),
  hotspotOrUsb('Hotspot / USB Tethering'),
  virtualOrVpn('Virtual / Tunnel'),
  other('Local Network');

  const NetworkConnectionKind(this.label);
  final String label;
}

/// Metadata for a usable local IPv4 network interface.
@immutable
class NetworkInterfaceInfo {
  const NetworkInterfaceInfo({
    required this.name,
    required this.address,
    required this.kind,
    required this.isPrivate,
    required this.priority,
  });

  final String name;
  final String address;
  final NetworkConnectionKind kind;
  final bool isPrivate;
  final int priority;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NetworkInterfaceInfo &&
        other.name == name &&
        other.address == address &&
        other.kind == kind &&
        other.isPrivate == isPrivate &&
        other.priority == priority;
  }

  @override
  int get hashCode => Object.hash(name, address, kind, isPrivate, priority);
}
