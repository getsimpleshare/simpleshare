import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:simpleshare/core/constants/app_constants.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/transfer/transfer_manager.dart';
import 'package:simpleshare/core/utils/uuid_generator.dart';
import 'package:simpleshare/features/pairing/data/pairing_token_generator.dart';
import 'package:simpleshare/features/text_sharing/domain/text_share_models.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

class _IncomingTextRuntime {
  _IncomingTextRuntime({
    required this.offer,
    required this.offerSecret,
    required this.expiresAt,
  });

  IncomingTextShareOffer offer;
  final String offerSecret;
  final DateTime expiresAt;
  final Completer<void> decisionSignal = Completer<void>();
}

@immutable
class TextShareState {
  const TextShareState({
    this.pendingOffers = const <IncomingTextShareOffer>[],
    this.recentShares = const <TextShareRecord>[],
  });

  final List<IncomingTextShareOffer> pendingOffers;
  final List<TextShareRecord> recentShares;
}

/// Handles offline peer-to-peer text, link, note, and explicit clipboard sharing
/// with mandatory receiver consent and strict payload size validation.
class TextShareManager {
  TextShareManager({
    required DeviceIdentity Function() getIdentity,
    required bool Function() isReceivingEnabled,
    PairingTokenGenerator? tokenGenerator,
    UuidGenerator? uuidGenerator,
    DateTime Function()? now,
  }) : _getIdentity = getIdentity,
       _isReceivingEnabled = isReceivingEnabled,
       _tokenGenerator = tokenGenerator ?? PairingTokenGenerator(),
       _uuidGenerator = uuidGenerator ?? UuidGenerator(),
       _now = now ?? DateTime.now;

  final DeviceIdentity Function() _getIdentity;
  final bool Function() _isReceivingEnabled;
  final PairingTokenGenerator _tokenGenerator;
  final UuidGenerator _uuidGenerator;
  final DateTime Function() _now;

  final Map<String, _IncomingTextRuntime> _incoming =
      <String, _IncomingTextRuntime>{};
  final List<TextShareRecord> _recentShares = <TextShareRecord>[];
  final StreamController<TextShareState> _stateController =
      StreamController<TextShareState>.broadcast();
  final HttpClient _httpClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..idleTimeout = const Duration(seconds: 20);

  Stream<TextShareState> get stateStream => _stateController.stream;
  TextShareState get currentState => TextShareState(
    pendingOffers: _incoming.values
        .where((e) => e.offer.status == TextShareStatus.awaitingApproval)
        .map((e) => e.offer)
        .toList(growable: false),
    recentShares: List<TextShareRecord>.unmodifiable(_recentShares),
  );

  void _emit() {
    if (!_stateController.isClosed) {
      _stateController.add(currentState);
    }
  }

  /// Sends a text or link offer explicitly initiated by the user to [peerIp]:[peerPort]
  /// and awaits receiver approval before returning.
  Future<TextShareRecord> sendTextOffer({
    required String peerDeviceName,
    required DevicePlatform peerPlatform,
    required String peerIp,
    required int peerPort,
    required String content,
    TextShareKind? kind,
    bool fromClipboard = false,
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Message cannot be empty.');
    }
    final byteLen = utf8.encode(trimmed).length;
    if (byteLen > SafeTextShareInspector.maxUtf8Bytes ||
        trimmed.length > SafeTextShareInspector.maxTextLength) {
      throw ArgumentError('Message exceeds maximum allowed size (64 KB).');
    }

    final shareId = _uuidGenerator.generateV4();
    final effectiveKind = kind ?? SafeTextShareInspector.classify(trimmed);
    final identity = _getIdentity();

    final record = TextShareRecord(
      shareId: shareId,
      isOutgoing: true,
      peerDeviceName: peerDeviceName,
      peerPlatform: peerPlatform,
      content: trimmed,
      kind: effectiveKind,
      status: TextShareStatus.awaitingApproval,
      timestamp: _now(),
      fromClipboard: fromClipboard,
    );

    try {
      final offerResp = await _postJson(
        ip: peerIp,
        port: peerPort,
        path: NetworkConstants.textOfferEndpoint,
        body: <String, dynamic>{
          'protocolVersion': AppConstants.protocolVersion,
          'shareId': shareId,
          'senderDeviceId': identity.deviceId,
          'senderDeviceName': identity.deviceName,
          'senderPlatform': identity.platform.wireValue,
          'kind': effectiveKind.name,
          'fromClipboard': fromClipboard,
          'content': trimmed,
        },
        timeout: const Duration(seconds: 8),
      );

      final secret = offerResp['offerSecret'] as String? ?? '';
      if (secret.isEmpty) {
        throw StateError('Peer did not return an offer secret.');
      }

      final deadline = _now().add(const Duration(seconds: 60));
      var finalStatus = TextShareStatus.failed;
      String? errorMessage = 'Timed out waiting for approval.';

      while (_now().isBefore(deadline)) {
        final statusResp = await _getJson(
          ip: peerIp,
          port: peerPort,
          path: '${NetworkConstants.textBasePath}/$shareId/status',
          query: const <String, String>{'waitMs': '15000'},
          headers: <String, String>{'X-Offer-Secret': secret},
          timeout: const Duration(seconds: 20),
        );
        final statusStr = statusResp['status'] as String?;
        if (statusStr == TextShareStatus.accepted.name) {
          finalStatus = TextShareStatus.accepted;
          errorMessage = null;
          break;
        }
        if (statusStr == TextShareStatus.declined.name) {
          finalStatus = TextShareStatus.declined;
          errorMessage = 'Declined by receiver.';
          break;
        }
      }

      final finalized = record.copyWith(
        status: finalStatus,
        errorMessage: errorMessage,
      );
      _recordItem(finalized);
      return finalized;
    } catch (error) {
      final failed = record.copyWith(
        status: TextShareStatus.failed,
        errorMessage: error.toString(),
      );
      _recordItem(failed);
      rethrow;
    }
  }

  Future<TransferHttpResponse> handleIncomingTextOffer({
    required Map<String, dynamic> body,
    required InternetAddress remoteAddress,
  }) async {
    if (!_isReceivingEnabled()) {
      return const TransferHttpResponse(
        statusCode: HttpStatus.serviceUnavailable,
        body: <String, dynamic>{
          'errorCode': 'RECEIVING_DISABLED',
          'error': 'Receiver is currently paused.',
        },
      );
    }

    final shareId = (body['shareId'] as String?)?.trim();
    final senderId = (body['senderDeviceId'] as String?)?.trim();
    final senderName = (body['senderDeviceName'] as String?)?.trim();
    final content = body['content'];

    if (shareId == null ||
        shareId.isEmpty ||
        senderId == null ||
        senderId.isEmpty ||
        senderName == null ||
        senderName.isEmpty ||
        content is! String ||
        content.trim().isEmpty) {
      return const TransferHttpResponse(
        statusCode: HttpStatus.badRequest,
        body: <String, dynamic>{
          'errorCode': 'INVALID_TEXT_OFFER',
          'error': 'Invalid text share request.',
        },
      );
    }

    if (senderId == _getIdentity().deviceId) {
      return const TransferHttpResponse(
        statusCode: HttpStatus.badRequest,
        body: <String, dynamic>{
          'errorCode': 'SELF_TRANSFER_NOT_ALLOWED',
          'error': 'Cannot share text with the same device.',
        },
      );
    }

    final trimmedContent = content.trim();
    if (trimmedContent.length > SafeTextShareInspector.maxTextLength ||
        utf8.encode(trimmedContent).length >
            SafeTextShareInspector.maxUtf8Bytes) {
      return const TransferHttpResponse(
        statusCode: HttpStatus.requestEntityTooLarge,
        body: <String, dynamic>{
          'errorCode': 'TEXT_TOO_LARGE',
          'error': 'Text share exceeds maximum allowed 64 KB limit.',
        },
      );
    }

    if (_incoming.containsKey(shareId)) {
      return const TransferHttpResponse(
        statusCode: HttpStatus.conflict,
        body: <String, dynamic>{
          'errorCode': 'DUPLICATE_SHARE_ID',
          'error': 'Duplicate text share ID.',
        },
      );
    }

    final platform = DevicePlatform.fromWireValue(
      body['senderPlatform'] as String?,
    );
    final kind = TextShareKind.fromWire(body['kind'] as String?);
    final fromClipboard = body['fromClipboard'] == true;
    final offerSecret = _tokenGenerator.generateToken();

    final offer = IncomingTextShareOffer(
      shareId: shareId,
      senderDeviceId: senderId,
      senderDeviceName: senderName,
      senderPlatform: platform,
      senderIp: remoteAddress.address,
      content: trimmedContent,
      kind: kind,
      receivedAt: _now(),
      status: TextShareStatus.awaitingApproval,
      fromClipboard: fromClipboard,
    );

    _incoming[shareId] = _IncomingTextRuntime(
      offer: offer,
      offerSecret: offerSecret,
      expiresAt: _now().add(const Duration(minutes: 2)),
    );
    _emit();

    return TransferHttpResponse(
      statusCode: HttpStatus.accepted,
      body: <String, dynamic>{
        'shareId': shareId,
        'status': 'awaitingApproval',
        'offerSecret': offerSecret,
      },
    );
  }

  Future<TransferHttpResponse> handleStatusRequest({
    required String shareId,
    required String? offerSecret,
    int waitMs = 0,
  }) async {
    final runtime = _incoming[shareId];
    if (runtime == null) {
      return const TransferHttpResponse(
        statusCode: HttpStatus.notFound,
        body: <String, dynamic>{
          'errorCode': 'NOT_FOUND',
          'error': 'Text share not found.',
        },
      );
    }
    if (offerSecret == null ||
        !PairingTokenGenerator.constantTimeEquals(
          runtime.offerSecret,
          offerSecret.trim(),
        )) {
      return const TransferHttpResponse(
        statusCode: HttpStatus.unauthorized,
        body: <String, dynamic>{
          'errorCode': 'UNAUTHORIZED',
          'error': 'Invalid offer secret.',
        },
      );
    }

    if (waitMs > 0 &&
        runtime.offer.status == TextShareStatus.awaitingApproval &&
        !runtime.decisionSignal.isCompleted) {
      try {
        await runtime.decisionSignal.future.timeout(
          Duration(milliseconds: waitMs.clamp(100, 20000)),
        );
      } on TimeoutException {
        // Return current state.
      }
    }

    return TransferHttpResponse(
      statusCode: HttpStatus.ok,
      body: <String, dynamic>{
        'shareId': shareId,
        'status': runtime.offer.status.name,
      },
    );
  }

  IncomingTextShareOffer? acceptIncomingText(String shareId) {
    final runtime = _incoming[shareId];
    if (runtime == null) return null;
    if (runtime.offer.status != TextShareStatus.awaitingApproval) {
      return runtime.offer;
    }
    runtime.offer = runtime.offer.copyWith(status: TextShareStatus.accepted);
    if (!runtime.decisionSignal.isCompleted) {
      runtime.decisionSignal.complete();
    }
    _recordItem(
      TextShareRecord(
        shareId: runtime.offer.shareId,
        isOutgoing: false,
        peerDeviceName: runtime.offer.senderDeviceName,
        peerPlatform: runtime.offer.senderPlatform,
        content: runtime.offer.content,
        kind: runtime.offer.kind,
        status: TextShareStatus.accepted,
        timestamp: _now(),
        fromClipboard: runtime.offer.fromClipboard,
      ),
    );
    return runtime.offer;
  }

  void declineIncomingText(String shareId) {
    final runtime = _incoming[shareId];
    if (runtime == null) return;
    if (runtime.offer.status != TextShareStatus.awaitingApproval) return;
    runtime.offer = runtime.offer.copyWith(status: TextShareStatus.declined);
    if (!runtime.decisionSignal.isCompleted) {
      runtime.decisionSignal.complete();
    }
    _recordItem(
      TextShareRecord(
        shareId: runtime.offer.shareId,
        isOutgoing: false,
        peerDeviceName: runtime.offer.senderDeviceName,
        peerPlatform: runtime.offer.senderPlatform,
        content: runtime.offer.content,
        kind: runtime.offer.kind,
        status: TextShareStatus.declined,
        timestamp: _now(),
        fromClipboard: runtime.offer.fromClipboard,
      ),
    );
  }

  void clearHistory() {
    _recentShares.clear();
    _emit();
  }

  void _recordItem(TextShareRecord record) {
    _recentShares.insert(0, record);
    if (_recentShares.length > 50) {
      _recentShares.removeRange(50, _recentShares.length);
    }
    _emit();
  }

  Future<Map<String, dynamic>> _postJson({
    required String ip,
    required int port,
    required String path,
    required Map<String, dynamic> body,
    required Duration timeout,
  }) async {
    final req = await _httpClient
        .postUrl(Uri(scheme: 'http', host: ip, port: port, path: path))
        .timeout(timeout);
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(body));
    final resp = await req.close().timeout(timeout);
    return _decodeJsonResponse(resp, timeout);
  }

  Future<Map<String, dynamic>> _getJson({
    required String ip,
    required int port,
    required String path,
    Map<String, String>? query,
    Map<String, String>? headers,
    required Duration timeout,
  }) async {
    final req = await _httpClient
        .getUrl(
          Uri(
            scheme: 'http',
            host: ip,
            port: port,
            path: path,
            queryParameters: query,
          ),
        )
        .timeout(timeout);
    headers?.forEach(req.headers.set);
    final resp = await req.close().timeout(timeout);
    return _decodeJsonResponse(resp, timeout);
  }

  Future<Map<String, dynamic>> _decodeJsonResponse(
    HttpClientResponse resp,
    Duration timeout,
  ) async {
    final raw = await utf8.decodeStream(resp).timeout(timeout);
    Map<String, dynamic> decoded = const <String, dynamic>{};
    if (raw.trim().isNotEmpty) {
      final parsed = jsonDecode(raw);
      if (parsed is Map<String, dynamic>) {
        decoded = parsed;
      }
    }
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return decoded;
    }
    throw HttpException(
      decoded['error'] as String? ?? 'HTTP ${resp.statusCode}',
    );
  }

  Future<void> dispose() async {
    for (final entry in _incoming.values) {
      if (!entry.decisionSignal.isCompleted) {
        entry.decisionSignal.complete();
      }
    }
    _incoming.clear();
    _httpClient.close(force: true);
    await _stateController.close();
  }
}
