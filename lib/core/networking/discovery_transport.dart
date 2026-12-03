import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:simpleshare/shared/models/discovered_device.dart';

/// Raw datagram packet paired with its OS-verified source IP address.
@immutable
class IncomingDiscoveryDatagram {
  const IncomingDiscoveryDatagram({
    required this.data,
    required this.sourceAddress,
    required this.source,
  });

  final List<int> data;
  final InternetAddress sourceAddress;
  final DiscoverySource source;
}

/// Transport contract for local device discovery.
///
/// Keeping discovery decoupled from raw UDP multicast allows UDP broadcast
/// fallback, manual IP probing, and QR pairing to plug into the same
/// [DiscoveryService] pipeline in later phases.
abstract interface class DiscoveryTransport {
  Stream<IncomingDiscoveryDatagram> get incomingDatagrams;
  bool get isActive;

  Future<void> start();
  Future<void> stop();
  Future<void> sendAnnouncement(List<int> payload);
}
