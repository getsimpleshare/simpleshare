import 'package:flutter/foundation.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

enum TextShareKind {
  plainText('Plain Text'),
  link('Link / URL'),
  note('Short Note'),
  contact('Contact Snippet');

  const TextShareKind(this.label);
  final String label;

  static TextShareKind fromWire(String? raw) {
    for (final v in TextShareKind.values) {
      if (v.name == raw) return v;
    }
    return TextShareKind.plainText;
  }
}

enum TextShareStatus {
  awaitingApproval('Waiting for Approval'),
  accepted('Accepted'),
  declined('Declined'),
  failed('Failed');

  const TextShareStatus(this.label);
  final String label;

  bool get isTerminal => this != awaitingApproval;
}

/// Pure offline URL/content classifier that extracts host/scheme locally
/// without performing any network requests or automatic browser launches.
class SafeTextShareInspector {
  const SafeTextShareInspector._();

  static const int maxTextLength = 16384; // 16K chars (~max 64 KB UTF-8)
  static const int maxUtf8Bytes = 65536;

  static TextShareKind classify(String content) {
    final trimmed = content.trim();
    if (tryExtractSafeUrlPreview(trimmed) != null) {
      return TextShareKind.link;
    }
    final lower = trimmed.toLowerCase();
    if (lower.contains('tel:') ||
        lower.contains('mailto:') ||
        (lower.contains('@') && trimmed.contains('\n'))) {
      return TextShareKind.contact;
    }
    if (trimmed.contains('\n') || trimmed.length > 140) {
      return TextShareKind.note;
    }
    return TextShareKind.plainText;
  }

  /// Returns an offline-safe preview summary (`host`, `scheme`) ONLY when the
  /// entire trimmed text parses cleanly as an http/https/mailto/tel URI.
  static ({String scheme, String displayHost})? tryExtractSafeUrlPreview(
    String raw,
  ) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.contains(RegExp(r'\s'))) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'http' || scheme == 'https') {
      if (uri.host.isEmpty) return null;
      final portPart = uri.hasPort ? ':${uri.port}' : '';
      return (scheme: scheme, displayHost: '${uri.host}$portPart');
    }
    if (scheme == 'mailto' || scheme == 'tel') {
      return (scheme: scheme, displayHost: uri.path);
    }
    return null;
  }
}

@immutable
class IncomingTextShareOffer {
  const IncomingTextShareOffer({
    required this.shareId,
    required this.senderDeviceId,
    required this.senderDeviceName,
    required this.senderPlatform,
    required this.senderIp,
    required this.content,
    required this.kind,
    required this.receivedAt,
    required this.status,
    this.fromClipboard = false,
  });

  final String shareId;
  final String senderDeviceId;
  final String senderDeviceName;
  final DevicePlatform senderPlatform;
  final String senderIp;
  final String content;
  final TextShareKind kind;
  final DateTime receivedAt;
  final TextShareStatus status;
  final bool fromClipboard;

  ({String scheme, String displayHost})? get urlPreview =>
      SafeTextShareInspector.tryExtractSafeUrlPreview(content);

  IncomingTextShareOffer copyWith({TextShareStatus? status}) {
    return IncomingTextShareOffer(
      shareId: shareId,
      senderDeviceId: senderDeviceId,
      senderDeviceName: senderDeviceName,
      senderPlatform: senderPlatform,
      senderIp: senderIp,
      content: content,
      kind: kind,
      receivedAt: receivedAt,
      status: status ?? this.status,
      fromClipboard: fromClipboard,
    );
  }
}

@immutable
class TextShareRecord {
  const TextShareRecord({
    required this.shareId,
    required this.isOutgoing,
    required this.peerDeviceName,
    required this.peerPlatform,
    required this.content,
    required this.kind,
    required this.status,
    required this.timestamp,
    this.fromClipboard = false,
    this.errorMessage,
  });

  final String shareId;
  final bool isOutgoing;
  final String peerDeviceName;
  final DevicePlatform peerPlatform;
  final String content;
  final TextShareKind kind;
  final TextShareStatus status;
  final DateTime timestamp;
  final bool fromClipboard;
  final String? errorMessage;

  TextShareRecord copyWith({TextShareStatus? status, String? errorMessage}) {
    return TextShareRecord(
      shareId: shareId,
      isOutgoing: isOutgoing,
      peerDeviceName: peerDeviceName,
      peerPlatform: peerPlatform,
      content: content,
      kind: kind,
      status: status ?? this.status,
      timestamp: timestamp,
      fromClipboard: fromClipboard,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}
