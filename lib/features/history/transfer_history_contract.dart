import 'package:flutter/foundation.dart';

/// Phase 2+ architectural contract for recording completed and cancelled
/// peer-to-peer transfers locally without external accounts or cloud sync.
@immutable
class TransferHistoryEntryContract {
  const TransferHistoryEntryContract({
    required this.transferId,
    required this.peerName,
    required this.completedAt,
    required this.totalBytes,
  });

  final String transferId;
  final String peerName;
  final DateTime completedAt;
  final int totalBytes;
}
