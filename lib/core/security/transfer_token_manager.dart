import 'package:simpleshare/features/pairing/data/pairing_token_generator.dart';

class _ScopedTransferAuth {
  _ScopedTransferAuth({
    required this.transferId,
    required this.senderDeviceId,
    required this.offerSecret,
    required this.expiresAt,
  });

  final String transferId;
  final String senderDeviceId;
  final String offerSecret;
  String? uploadToken;
  final DateTime expiresAt;
  bool revoked = false;
}

/// Issues and validates scoped, expiring per-transfer authorization tokens.
class TransferTokenManager {
  TransferTokenManager({
    PairingTokenGenerator? tokenGenerator,
    DateTime Function()? now,
  }) : _tokenGenerator = tokenGenerator ?? PairingTokenGenerator(),
       _now = now ?? DateTime.now;

  final PairingTokenGenerator _tokenGenerator;
  final DateTime Function() _now;
  final Map<String, _ScopedTransferAuth> _entries =
      <String, _ScopedTransferAuth>{};

  /// Registers a pending transfer and returns a secret for the sender to query
  /// approval status before an upload token is issued.
  String createOfferSecret({
    required String transferId,
    required String senderDeviceId,
    required Duration ttl,
  }) {
    final secret = _tokenGenerator.generateToken();
    _entries[transferId] = _ScopedTransferAuth(
      transferId: transferId,
      senderDeviceId: senderDeviceId,
      offerSecret: secret,
      expiresAt: _now().add(ttl),
    );
    return secret;
  }

  /// Issues the upload/control bearer token once the receiver approves.
  String issueUploadToken(String transferId, {required Duration ttl}) {
    final entry = _entries[transferId];
    if (entry == null || entry.revoked) {
      throw StateError('No active transfer entry for $transferId.');
    }
    final token = _tokenGenerator.generateToken(byteLength: 24);
    entry.uploadToken = token;
    _entries[transferId] = _ScopedTransferAuth(
      transferId: entry.transferId,
      senderDeviceId: entry.senderDeviceId,
      offerSecret: entry.offerSecret,
      expiresAt: _now().add(ttl),
    )..uploadToken = token;
    return token;
  }

  bool validateOfferSecret({
    required String transferId,
    required String? offerSecret,
  }) {
    if (offerSecret == null || offerSecret.isEmpty) return false;
    final entry = _entries[transferId];
    if (entry == null || entry.revoked || _now().isAfter(entry.expiresAt)) {
      return false;
    }
    return PairingTokenGenerator.constantTimeEquals(
      entry.offerSecret,
      offerSecret.trim(),
    );
  }

  bool validateBearerToken({
    required String transferId,
    required String? authorizationHeader,
  }) {
    if (authorizationHeader == null) return false;
    const prefix = 'Bearer ';
    if (!authorizationHeader.startsWith(prefix)) return false;
    final token = authorizationHeader.substring(prefix.length).trim();
    if (token.isEmpty) return false;

    final entry = _entries[transferId];
    if (entry == null ||
        entry.revoked ||
        entry.uploadToken == null ||
        _now().isAfter(entry.expiresAt)) {
      return false;
    }
    return PairingTokenGenerator.constantTimeEquals(entry.uploadToken!, token);
  }

  void revokeUploadToken(String transferId) {
    final entry = _entries[transferId];
    if (entry != null) {
      entry.uploadToken = null;
    }
  }

  void revoke(String transferId) {
    final entry = _entries.remove(transferId);
    entry?.revoked = true;
  }

  void clear() {
    for (final entry in _entries.values) {
      entry.revoked = true;
    }
    _entries.clear();
  }
}
