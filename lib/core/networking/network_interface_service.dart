import 'dart:io';

import 'package:simpleshare/core/security/local_network_policy.dart';
import 'package:simpleshare/core/utils/app_logger.dart';
import 'package:simpleshare/shared/models/network_interface_info.dart';

typedef InterfaceLister = Future<List<NetworkInterface>> Function();

/// Detects usable local IPv4 interfaces across Wi-Fi, Ethernet,
/// mobile hotspots, and USB tethering adapters.
class NetworkInterfaceService {
  NetworkInterfaceService({InterfaceLister? interfaceLister})
    : _interfaceLister = interfaceLister ?? _defaultInterfaceLister;

  final InterfaceLister _interfaceLister;
  final AppLogger _logger = const AppLogger('NetworkInterfaceService');

  static Future<List<NetworkInterface>> _defaultInterfaceLister() {
    return NetworkInterface.list(
      includeLoopback: false,
      includeLinkLocal: false,
      type: InternetAddressType.IPv4,
    );
  }

  /// Returns active, non-loopback, non-link-local IPv4 interfaces sorted by
  /// usability (physical/tethering private LAN interfaces before virtual/VPN).
  Future<List<NetworkInterfaceInfo>> getUsableInterfaces() async {
    try {
      final rawInterfaces = await _interfaceLister();
      return extractUsableInterfaces(rawInterfaces);
    } on SocketException catch (error) {
      _logger.warning('Failed to enumerate network interfaces', error);
      return const <NetworkInterfaceInfo>[];
    } catch (error) {
      _logger.warning('Unexpected error listing network interfaces', error);
      return const <NetworkInterfaceInfo>[];
    }
  }

  /// Pure extraction and classification helper for testing and reuse.
  List<NetworkInterfaceInfo> extractUsableInterfaces(
    List<NetworkInterface> rawInterfaces,
  ) {
    final results = <NetworkInterfaceInfo>[];
    final seenAddresses = <String>{};

    for (final iface in rawInterfaces) {
      final kind = classifyInterface(iface.name);
      for (final address in iface.addresses) {
        if (!LocalNetworkPolicy.isUsableIpv4(address)) {
          continue;
        }
        final ip = address.address;
        if (!seenAddresses.add(ip)) {
          continue;
        }
        final isPrivate = LocalNetworkPolicy.isPrivateIpv4(address);
        results.add(
          NetworkInterfaceInfo(
            name: iface.name,
            address: ip,
            kind: kind,
            isPrivate: isPrivate,
            priority: _computePriority(kind, isPrivate, ip),
          ),
        );
      }
    }

    results.sort((a, b) {
      final byPriority = a.priority.compareTo(b.priority);
      if (byPriority != 0) return byPriority;
      return a.name.compareTo(b.name);
    });
    return List<NetworkInterfaceInfo>.unmodifiable(results);
  }

  static NetworkConnectionKind classifyInterface(String name) {
    final lower = name.toLowerCase();
    if (_containsAny(lower, const [
      'vethernet',
      'wsl',
      'vmware',
      'virtualbox',
      'vbox',
      'hyper-v',
      'docker',
      'tailscale',
      'zerotier',
      'wireguard',
      'utun',
      'tun',
      'tap',
      'vpn',
    ])) {
      return NetworkConnectionKind.virtualOrVpn;
    }

    if (_containsAny(lower, const [
      'rndis',
      'usb',
      'tether',
      'ap0',
      'swlan',
      'softap',
      'local area connection*',
    ])) {
      return NetworkConnectionKind.hotspotOrUsb;
    }

    if (_containsAny(lower, const ['wi-fi', 'wifi', 'wlan', 'wl'])) {
      return NetworkConnectionKind.wifi;
    }

    if (_containsAny(lower, const ['ethernet', 'eth', 'en0', 'en1', 'enp'])) {
      return NetworkConnectionKind.ethernet;
    }

    return NetworkConnectionKind.other;
  }

  static int _computePriority(
    NetworkConnectionKind kind,
    bool isPrivate,
    String ip,
  ) {
    final base = switch (kind) {
      NetworkConnectionKind.wifi => 0,
      NetworkConnectionKind.hotspotOrUsb => 1,
      NetworkConnectionKind.ethernet => 2,
      NetworkConnectionKind.other => 3,
      NetworkConnectionKind.virtualOrVpn => 10,
    };
    // Windows Mobile Hotspot (192.168.137.x) and Android Hotspot (192.168.43.x)
    // are active LANs even if the OS labels the adapter generically.
    final hotspotBonus =
        (ip.startsWith('192.168.137.') || ip.startsWith('192.168.43.')) ? 0 : 1;
    final privatePenalty = isPrivate ? 0 : 20;
    return base * 2 + hotspotBonus + privatePenalty;
  }

  static bool _containsAny(String value, List<String> needles) {
    for (final needle in needles) {
      if (value.contains(needle)) return true;
    }
    return false;
  }
}
