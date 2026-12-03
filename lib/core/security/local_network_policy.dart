import 'dart:io';

/// Helpers for classifying local network IPv4 addresses and reserving
/// architectural hooks for Phase 2+ session tokens and pairing validation.
class LocalNetworkPolicy {
  const LocalNetworkPolicy._();

  /// Returns true when [address] is a non-loopback, non-link-local IPv4 address.
  static bool isUsableIpv4(InternetAddress address) {
    if (address.type != InternetAddressType.IPv4) return false;
    if (address.isLoopback || address.isLinkLocal) return false;
    final raw = address.rawAddress;
    if (raw.length != 4) return false;
    // Reject 0.0.0.0/8 unspecified and 169.254.0.0/16 link-local explicitly.
    if (raw[0] == 0) return false;
    if (raw[0] == 169 && raw[1] == 254) return false;
    if (raw[0] == 127) return false;
    return true;
  }

  /// Returns true if [address] falls inside RFC 1918 private IPv4 ranges
  /// or CGNAT (100.64.0.0/10) commonly used by tethering/hotspot subnets.
  static bool isPrivateIpv4(InternetAddress address) {
    if (!isUsableIpv4(address)) return false;
    final raw = address.rawAddress;
    final a = raw[0];
    final b = raw[1];
    if (a == 10) return true;
    if (a == 172 && b >= 16 && b <= 31) return true;
    if (a == 192 && b == 168) return true;
    if (a == 100 && b >= 64 && b <= 127) return true;
    return false;
  }
}

/// Phase 2+ architectural seam for validating incoming HTTP transfer requests
/// using temporary pairing/session tokens.
abstract interface class RequestAuthorizer {
  bool isAuthorized({
    required InternetAddress remoteAddress,
    String? authorizationToken,
  });
}
