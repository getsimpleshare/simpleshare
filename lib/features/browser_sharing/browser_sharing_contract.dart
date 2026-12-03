import 'package:flutter/foundation.dart';

/// Phase 3+ architectural contract for local browser-based sharing served
/// by the same [LocalHttpServer] and transfer engine as native peers.
@immutable
class BrowserShareSessionContract {
  const BrowserShareSessionContract({
    required this.shareUrl,
    required this.isActive,
  });

  final String shareUrl;
  final bool isActive;
}
