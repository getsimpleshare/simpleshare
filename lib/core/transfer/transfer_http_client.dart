import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:simpleshare/core/constants/app_constants.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/files/file_manifest.dart';
import 'package:simpleshare/core/files/file_source.dart';
import 'package:simpleshare/core/transfer/compression_policy.dart';
import 'package:simpleshare/core/transfer/transfer_integrity.dart';
import 'package:simpleshare/shared/models/device_identity.dart';

class TransferProtocolException implements Exception {
  const TransferProtocolException(
    this.errorCode,
    this.message, [
    this.statusCode,
  ]);

  final String errorCode;
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class OfferAcceptanceResult {
  const OfferAcceptanceResult({
    required this.accepted,
    this.uploadToken,
    this.destinationLabel,
    this.reason,
  });

  final bool accepted;
  final String? uploadToken;
  final String? destinationLabel;
  final String? reason;
}

/// Persistent keep-alive HTTP client for SimpleShare's streaming transfer protocol.
///
/// Reuses TCP connections across control calls, file uploads, and verification
/// requests to minimize handshakes and maximize throughput over LAN/Wi-Fi.
class TransferHttpClient {
  TransferHttpClient({
    Duration controlTimeout = const Duration(seconds: 10),
    int maxConnectionsPerHost = 8,
  }) : _controlTimeout = controlTimeout,
       _maxConnectionsPerHost = maxConnectionsPerHost;

  final Duration _controlTimeout;
  final int _maxConnectionsPerHost;

  HttpClient? _controlClient;
  HttpClient? _uploadClient;
  final Set<HttpClientRequest> _activeRequests = <HttpClientRequest>{};

  HttpClient _getControlClient() {
    return _controlClient ??= _buildClient(timeout: _controlTimeout);
  }

  HttpClient _getUploadClient() {
    return _uploadClient ??= _buildClient(timeout: const Duration(seconds: 15));
  }

  HttpClient _buildClient({required Duration timeout}) {
    return HttpClient()
      ..connectionTimeout = timeout
      ..idleTimeout = const Duration(seconds: 30)
      ..maxConnectionsPerHost = _maxConnectionsPerHost
      ..autoUncompress = true;
  }

  void abortAllActiveUploads() {
    for (final req in _activeRequests.toList()) {
      try {
        req.abort();
      } catch (_) {}
    }
    _activeRequests.clear();

    final oldUpload = _uploadClient;
    _uploadClient = null;
    if (oldUpload != null) {
      try {
        oldUpload.close(force: true);
      } catch (_) {}
    }
  }

  void dispose() {
    abortAllActiveUploads();
    final oldControl = _controlClient;
    _controlClient = null;
    if (oldControl != null) {
      try {
        oldControl.close(force: true);
      } catch (_) {}
    }
  }

  Future<String> sendOffer({
    required String targetIp,
    required int targetPort,
    required DeviceIdentity localIdentity,
    required int localHttpPort,
    required TransferManifest manifest,
  }) async {
    final resp = await _requestJson(
      client: _getControlClient(),
      method: 'POST',
      ip: targetIp,
      port: targetPort,
      path: NetworkConstants.transfersOfferEndpoint,
      timeout: _controlTimeout,
      body: <String, dynamic>{
        'protocolVersion': AppConstants.protocolVersion,
        'transferId': manifest.transferId,
        'senderDeviceId': localIdentity.deviceId,
        'senderDeviceName': localIdentity.deviceName,
        'senderPlatform': localIdentity.platform.wireValue,
        'senderHttpPort': localHttpPort,
        'supportsCompression': true,
        'manifest': manifest.toJson(),
      },
    );
    final secret = resp['offerSecret'] as String?;
    if (secret == null || secret.isEmpty) {
      throw const TransferProtocolException(
        'INVALID_RESPONSE',
        'Receiver did not return an offer secret.',
      );
    }
    return secret;
  }

  Future<OfferAcceptanceResult> waitForApproval({
    required String targetIp,
    required int targetPort,
    required String transferId,
    required String offerSecret,
    required Duration approvalTimeout,
    required bool Function() isCancelled,
  }) async {
    final client = _getControlClient();
    final deadline = DateTime.now().add(approvalTimeout);
    while (DateTime.now().isBefore(deadline)) {
      if (isCancelled()) {
        return const OfferAcceptanceResult(
          accepted: false,
          reason: 'Cancelled by sender.',
        );
      }

      final remaining = deadline.difference(DateTime.now());
      final waitMs = remaining.inMilliseconds.clamp(1000, 15000);

      final resp = await _requestJson(
        client: client,
        method: 'GET',
        ip: targetIp,
        port: targetPort,
        path: '${NetworkConstants.transfersBasePath}/$transferId/status',
        queryParameters: <String, String>{'waitMs': waitMs.toString()},
        headers: <String, String>{'X-Offer-Secret': offerSecret},
        timeout: Duration(milliseconds: waitMs + 5000),
      );

      final status = resp['status'] as String?;
      if (status == 'transferring' || status == 'accepted') {
        return OfferAcceptanceResult(
          accepted: true,
          uploadToken: resp['uploadToken'] as String?,
          destinationLabel: resp['destinationLabel'] as String?,
        );
      }
      if (status == 'declined') {
        return OfferAcceptanceResult(
          accepted: false,
          reason: (resp['reason'] as String?) ?? 'Declined by receiver.',
        );
      }
      if (status == 'cancelled' || status == 'failed') {
        return OfferAcceptanceResult(
          accepted: false,
          reason: (resp['reason'] as String?) ?? 'Transfer was $status.',
        );
      }
    }
    return const OfferAcceptanceResult(
      accepted: false,
      reason: 'Timed out waiting for receiver approval.',
    );
  }

  /// Streams a single [FileSource] starting at [offset] with `O(chunkSize)` memory
  /// over a persistent HTTP keep-alive connection, honoring TCP backpressure
  /// without per-chunk flush stalls.
  Future<void> uploadFile({
    required String targetIp,
    required int targetPort,
    required String transferId,
    required String uploadToken,
    required FileSource source,
    required int offset,
    int chunkSize = NetworkConstants.defaultStreamChunkBytes,
    bool smartCompressionEnabled = false,
    required void Function(int totalSentBytes) onProgress,
    required bool Function() shouldStop,
  }) async {
    final client = _getUploadClient();
    HttpClientRequest? activeReq;

    try {
      final uri = Uri(
        scheme: 'http',
        host: targetIp,
        port: targetPort,
        path:
            '${NetworkConstants.transfersBasePath}/$transferId/files/${source.fileId}',
      );

      final compressOnWire =
          offset == 0 &&
          SmartCompressionPolicy.shouldCompress(
            compressionEnabled: smartCompressionEnabled,
            fileName: source.name,
            fileSize: source.size,
            mimeType: source.mimeType,
          );

      final useInlineSmallVerify =
          offset == 0 &&
          !compressOnWire &&
          source.size <= NetworkConstants.smallFileInlineVerifyThresholdBytes;

      if (useInlineSmallVerify) {
        await _uploadSmallFileInline(
          client: client,
          uri: uri,
          uploadToken: uploadToken,
          source: source,
          chunkSize: chunkSize,
          onProgress: onProgress,
          shouldStop: shouldStop,
        );
        return;
      }

      final request = await client.putUrl(uri);
      activeReq = request;
      _activeRequests.add(request);

      final remainingBytes = source.size - offset;
      request.persistentConnection = true;
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $uploadToken',
      );
      request.headers.set('X-SimpleShare-Offset', offset.toString());
      request.headers.contentType = ContentType.binary;
      if (compressOnWire) {
        request.headers.set('X-SimpleShare-Encoding', 'gzip');
        request.headers.chunkedTransferEncoding = true;
      } else {
        request.contentLength = remainingBytes;
      }

      final hasher = offset == 0 ? StreamingSha256Sink() : null;
      var sentTotal = offset;
      final byteStream = await source.openRead(
        offset: offset,
        chunkSize: chunkSize,
      );

      try {
        final trackedStream = byteStream.map((chunk) {
          if (shouldStop()) {
            throw const TransferProtocolException(
              'STOPPED',
              'Transfer stopped.',
            );
          }
          if (chunk.isEmpty) return chunk;
          hasher?.add(chunk);
          sentTotal += chunk.length;
          onProgress(sentTotal);
          return chunk;
        });

        final wireStream = compressOnWire
            ? gzip.encoder.bind(trackedStream)
            : trackedStream;

        await request.addStream(wireStream);
      } catch (error) {
        hasher?.discard();
        if (error is TransferProtocolException) rethrow;
        if (shouldStop()) {
          throw const TransferProtocolException('STOPPED', 'Transfer stopped.');
        }
        rethrow;
      }

      final response = await request.close();
      _activeRequests.remove(request);
      activeReq = null;

      final respText = await utf8.decodeStream(response);
      final respJson = _decodeMap(respText);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        hasher?.discard();
        throw TransferProtocolException(
          respJson['errorCode'] as String? ?? 'UPLOAD_FAILED',
          respJson['error'] as String? ??
              'Upload failed (${response.statusCode}).',
          response.statusCode,
        );
      }

      final fullSha256 = hasher != null
          ? hasher.close()
          : await TransferIntegrity.computeSha256(
              await source.openRead(offset: 0, chunkSize: chunkSize),
            );

      final verifyResp = await _requestJson(
        client: client,
        method: 'POST',
        ip: targetIp,
        port: targetPort,
        path:
            '${NetworkConstants.transfersBasePath}/$transferId/files/${source.fileId}/verify',
        headers: <String, String>{
          HttpHeaders.authorizationHeader: 'Bearer $uploadToken',
        },
        timeout: const Duration(seconds: 30),
        body: <String, dynamic>{'sha256': fullSha256},
      );

      if (verifyResp['verified'] != true) {
        throw const TransferProtocolException(
          'CHECKSUM_MISMATCH',
          'SHA-256 integrity check failed.',
        );
      }
    } on SocketException catch (error) {
      throw TransferProtocolException(
        'NETWORK_INTERRUPTED',
        'Connection interrupted: ${error.message}',
      );
    } on HttpException catch (error) {
      throw TransferProtocolException(
        'NETWORK_INTERRUPTED',
        'HTTP stream interrupted: ${error.message}',
      );
    } finally {
      if (activeReq != null) {
        _activeRequests.remove(activeReq);
      }
    }
  }

  /// Fast single-round-trip path for small files (`<= 512 KiB`) over HTTP
  /// keep-alive. Computes SHA-256 upfront on the single bounded buffer and passes
  /// `X-SimpleShare-Sha256`, falling back to explicit `/verify` for older peers.
  Future<void> _uploadSmallFileInline({
    required HttpClient client,
    required Uri uri,
    required String uploadToken,
    required FileSource source,
    required int chunkSize,
    required void Function(int totalSentBytes) onProgress,
    required bool Function() shouldStop,
  }) async {
    if (shouldStop()) {
      throw const TransferProtocolException('STOPPED', 'Transfer stopped.');
    }

    final chunks = <List<int>>[];
    var totalRead = 0;
    final hasher = StreamingSha256Sink();
    final stream = await source.openRead(offset: 0, chunkSize: chunkSize);
    try {
      await for (final chunk in stream) {
        if (shouldStop()) {
          throw const TransferProtocolException('STOPPED', 'Transfer stopped.');
        }
        if (chunk.isEmpty) continue;
        chunks.add(chunk);
        hasher.add(chunk);
        totalRead += chunk.length;
      }
    } catch (_) {
      hasher.discard();
      rethrow;
    }
    final fullSha256 = hasher.close();

    final request = await client.putUrl(uri);
    _activeRequests.add(request);
    try {
      request.persistentConnection = true;
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $uploadToken',
      );
      request.headers.set('X-SimpleShare-Offset', '0');
      request.headers.set('X-SimpleShare-Sha256', fullSha256);
      request.headers.contentType = ContentType.binary;
      request.contentLength = totalRead;

      for (final c in chunks) {
        request.add(c);
      }

      final response = await request.close();
      _activeRequests.remove(request);
      onProgress(totalRead);

      final respText = await utf8.decodeStream(response);
      final respJson = _decodeMap(respText);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw TransferProtocolException(
          respJson['errorCode'] as String? ?? 'UPLOAD_FAILED',
          respJson['error'] as String? ??
              'Upload failed (${response.statusCode}).',
          response.statusCode,
        );
      }

      if (respJson['verified'] == true) {
        return;
      }

      final verifyResp = await _requestJson(
        client: client,
        method: 'POST',
        ip: uri.host,
        port: uri.port,
        path: '${uri.path}/verify',
        headers: <String, String>{
          HttpHeaders.authorizationHeader: 'Bearer $uploadToken',
        },
        timeout: const Duration(seconds: 30),
        body: <String, dynamic>{'sha256': fullSha256},
      );

      if (verifyResp['verified'] != true) {
        throw const TransferProtocolException(
          'CHECKSUM_MISMATCH',
          'SHA-256 integrity check failed.',
        );
      }
    } finally {
      _activeRequests.remove(request);
    }
  }

  /// Queries confirmed partial byte offsets on the receiver for resume.
  Future<Map<String, int>> queryResumeOffsets({
    required String targetIp,
    required int targetPort,
    required String transferId,
    required String uploadToken,
  }) async {
    final resp = await _requestJson(
      client: _getControlClient(),
      method: 'POST',
      ip: targetIp,
      port: targetPort,
      path: '${NetworkConstants.transfersBasePath}/$transferId/resume',
      headers: <String, String>{
        HttpHeaders.authorizationHeader: 'Bearer $uploadToken',
      },
      timeout: _controlTimeout,
      body: const <String, dynamic>{},
    );
    final rawOffsets = resp['offsets'] as Map<String, dynamic>? ?? const {};
    return rawOffsets.map(
      (key, value) => MapEntry(key, (value as num?)?.toInt() ?? 0),
    );
  }

  Future<void> notifyCancel({
    required String targetIp,
    required int targetPort,
    required String transferId,
    String? uploadToken,
    String? offerSecret,
  }) async {
    try {
      await _requestJson(
        client: _getControlClient(),
        method: 'POST',
        ip: targetIp,
        port: targetPort,
        path: '${NetworkConstants.transfersBasePath}/$transferId/cancel',
        headers: <String, String>{
          if (uploadToken != null)
            HttpHeaders.authorizationHeader: 'Bearer $uploadToken',
          'X-Offer-Secret': ?offerSecret,
        },
        timeout: const Duration(seconds: 3),
        body: const <String, dynamic>{},
      );
    } catch (_) {
      // Best effort if peer is unreachable.
    }
  }

  Future<Map<String, dynamic>> _requestJson({
    required HttpClient client,
    required String method,
    required String ip,
    required int port,
    required String path,
    required Duration timeout,
    Map<String, String>? queryParameters,
    Map<String, String>? headers,
    Map<String, dynamic>? body,
  }) async {
    try {
      final uri = Uri(
        scheme: 'http',
        host: ip,
        port: port,
        path: path,
        queryParameters: queryParameters,
      );
      final request = await client.openUrl(method, uri).timeout(timeout);
      request.persistentConnection = true;
      headers?.forEach(request.headers.set);
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      final response = await request.close().timeout(timeout);
      final text = await utf8.decodeStream(response).timeout(timeout);
      final decoded = _decodeMap(text);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded;
      }
      throw TransferProtocolException(
        decoded['errorCode'] as String? ?? 'HTTP_${response.statusCode}',
        decoded['error'] as String? ??
            'Transfer error (${response.statusCode}).',
        response.statusCode,
      );
    } on TimeoutException {
      throw const TransferProtocolException(
        'TIMEOUT',
        'Request timed out on the local network.',
      );
    } on SocketException catch (error) {
      throw TransferProtocolException(
        'NETWORK_ERROR',
        'Could not reach device ($ip:$port): ${error.message}',
      );
    }
  }

  Map<String, dynamic> _decodeMap(String text) {
    if (text.trim().isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(text);
    if (decoded is Map<String, dynamic>) return decoded;
    return <String, dynamic>{};
  }
}
