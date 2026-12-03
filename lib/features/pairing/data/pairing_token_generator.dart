import 'dart:convert';
import 'dart:math';

/// Generates cryptographically secure random tokens and session IDs.
class PairingTokenGenerator {
  PairingTokenGenerator([Random? random]) : _random = random ?? Random.secure();

  final Random _random;

  String generateToken({int byteLength = 24}) {
    final bytes = List<int>.generate(byteLength, (_) => _random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  String generateSessionId() => generateToken(byteLength: 16);

  /// Constant-time string comparison to avoid timing side-channels on tokens.
  static bool constantTimeEquals(String a, String b) {
    final bytesA = utf8.encode(a);
    final bytesB = utf8.encode(b);
    if (bytesA.length != bytesB.length) {
      return false;
    }
    var diff = 0;
    for (var i = 0; i < bytesA.length; i++) {
      diff |= bytesA[i] ^ bytesB[i];
    }
    return diff == 0;
  }
}
