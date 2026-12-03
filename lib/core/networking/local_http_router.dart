import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/networking/discovery_packet.dart';
import 'package:simpleshare/core/transfer/transfer_manager.dart';
import 'package:simpleshare/core/utils/app_logger.dart';
import 'package:simpleshare/features/browser_sharing/data/browser_web_router.dart';
import 'package:simpleshare/features/discovery/discovery_service.dart';
import 'package:simpleshare/features/pairing/data/pairing_session_manager.dart';
import 'package:simpleshare/features/text_sharing/data/text_share_manager.dart';
import 'package:simpleshare/shared/models/device_identity.dart';

/// Handles HTTP routing separately from [LocalHttpServer] lifecycle management.
class LocalHttpRouter {
  LocalHttpRouter({
    required DeviceIdentity Function() getIdentity,
    required int Function() getPort,
    PairingSessionManager? pairingSessionManager,
    TransferManager? transferManager,
    BrowserWebRouter? browserWebRouter,
    DiscoveryService? discoveryService,
    TextShareManager? textShareManager,
    DateTime Function()? now,
  }) : _getIdentity = getIdentity,
       _getPort = getPort,
       _pairingSessionManager = pairingSessionManager,
       _transferManager = transferManager,
       _browserWebRouter = browserWebRouter,
       _discoveryService = discoveryService,
       _textShareManager = textShareManager,
       _now = now ?? DateTime.now;

  static const int _maxJsonBodyBytes = 10 * 1024 * 1024; // Up to 10MB manifest

  final DeviceIdentity Function() _getIdentity;
  final int Function() _getPort;
  final PairingSessionManager? _pairingSessionManager;
  final TransferManager? _transferManager;
  final BrowserWebRouter? _browserWebRouter;
  final DiscoveryService? _discoveryService;
  final TextShareManager? _textShareManager;
  final DateTime Function() _now;
  final AppLogger _logger = const AppLogger('LocalHttpRouter');

  Future<void> handleRequest(HttpRequest request) async {
    try {
      final path = request.uri.path;
      final method = request.method.toUpperCase();

      if (_browserWebRouter != null && _browserWebRouter.canHandle(path)) {
        await _browserWebRouter.handleRequest(request);
        return;
      }

      if (path == NetworkConstants.healthEndpoint) {
        if (method != 'GET') {
          await _sendMethodNotAllowed(request, allowed: 'GET');
          return;
        }
        await _handleHealth(request);
        return;
      }

      if (path == NetworkConstants.deviceEndpoint) {
        if (method != 'GET') {
          await _sendMethodNotAllowed(request, allowed: 'GET');
          return;
        }
        await _handleDevice(request);
        return;
      }

      if (path == NetworkConstants.registerEndpoint) {
        if (method != 'POST') {
          await _sendMethodNotAllowed(request, allowed: 'POST');
          return;
        }
        await _handleRegister(request);
        return;
      }

      if (path == NetworkConstants.pairEndpoint ||
          path == NetworkConstants.pairConfirmEndpoint ||
          path == NetworkConstants.pairCompleteEndpoint ||
          path == NetworkConstants.pairDisconnectEndpoint) {
        if (method != 'POST') {
          await _sendMethodNotAllowed(request, allowed: 'POST');
          return;
        }
        await _handlePairingRoute(request, path);
        return;
      }

      if (path.startsWith(NetworkConstants.transfersBasePath)) {
        await _handleTransferRoute(request, path, method);
        return;
      }

      if (path.startsWith(NetworkConstants.textBasePath)) {
        await _handleTextRoute(request, path, method);
        return;
      }

      await _sendJson(
        request.response,
        statusCode: HttpStatus.notFound,
        body: <String, dynamic>{
          'errorCode': 'NOT_FOUND',
          'error': 'Not found',
          'path': path,
        },
      );
    } catch (error, stackTrace) {
      _logger.error(
        'Unhandled error serving ${request.uri.path}',
        error,
        stackTrace,
      );
      try {
        await _sendJson(
          request.response,
          statusCode: HttpStatus.internalServerError,
          body: <String, dynamic>{
            'errorCode': 'INTERNAL_ERROR',
            'error': 'Internal server error',
          },
        );
      } catch (_) {
        // Response may already be closed if client disconnected.
      }
    }
  }

  Future<void> _handleHealth(HttpRequest request) async {
    final identity = _getIdentity();
    await _sendJson(
      request.response,
      statusCode: HttpStatus.ok,
      body: <String, dynamic>{
        'status': 'ok',
        'service': 'simpleshare',
        'protocolVersion': identity.protocolVersion,
        'httpPort': _getPort(),
        'timestamp': _now().toUtc().toIso8601String(),
      },
    );
  }

  Future<void> _handleDevice(HttpRequest request) async {
    final identity = _getIdentity();
    await _sendJson(
      request.response,
      statusCode: HttpStatus.ok,
      body: identity.toPublicJson(httpPort: _getPort()),
    );
  }

  Future<void> _handleRegister(HttpRequest request) async {
    final body = await _readJsonBody(request);
    if (body == null) {
      await _sendJson(
        request.response,
        statusCode: HttpStatus.badRequest,
        body: <String, dynamic>{
          'errorCode': 'INVALID_JSON',
          'error': 'Registration payload must be a valid JSON object.',
        },
      );
      return;
    }

    final packet = DiscoveryPacket.tryParseMap(body);
    if (packet == null) {
      await _sendJson(
        request.response,
        statusCode: HttpStatus.badRequest,
        body: <String, dynamic>{
          'errorCode': 'INVALID_DISCOVERY_PACKET',
          'error': 'Malformed discovery registration payload.',
        },
      );
      return;
    }

    final remoteAddress =
        request.connectionInfo?.remoteAddress ?? InternetAddress.loopbackIPv4;
    _discoveryService?.registerHttpPeer(
      packet: packet,
      sourceAddress: remoteAddress,
    );

    final reply = DiscoveryPacket.helloFromIdentity(
      identity: _getIdentity(),
      httpPort: _getPort(),
    );
    await _sendJson(
      request.response,
      statusCode: HttpStatus.ok,
      body: reply.toJson(),
    );
  }

  Future<void> _handleTextRoute(
    HttpRequest request,
    String path,
    String method,
  ) async {
    final textManager = _textShareManager;
    if (textManager == null) {
      await _sendJson(
        request.response,
        statusCode: HttpStatus.serviceUnavailable,
        body: <String, dynamic>{
          'errorCode': 'TEXT_SHARE_UNAVAILABLE',
          'error': 'Text sharing service is not initialized.',
        },
      );
      return;
    }

    final remoteAddress =
        request.connectionInfo?.remoteAddress ?? InternetAddress.loopbackIPv4;

    if (path == NetworkConstants.textOfferEndpoint) {
      if (method != 'POST') {
        await _sendMethodNotAllowed(request, allowed: 'POST');
        return;
      }
      final body = await _readJsonBody(request);
      if (body == null) {
        await _sendJson(
          request.response,
          statusCode: HttpStatus.badRequest,
          body: <String, dynamic>{'errorCode': 'INVALID_JSON'},
        );
        return;
      }
      final res = await textManager.handleIncomingTextOffer(
        body: body,
        remoteAddress: remoteAddress,
      );
      await _sendJson(
        request.response,
        statusCode: res.statusCode,
        body: res.body,
      );
      return;
    }

    final subPath = path.substring(NetworkConstants.textBasePath.length);
    final segments = subPath.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.length != 2 || segments[1] != 'status') {
      await _sendJson(
        request.response,
        statusCode: HttpStatus.notFound,
        body: <String, dynamic>{'errorCode': 'NOT_FOUND'},
      );
      return;
    }
    if (method != 'GET') {
      await _sendMethodNotAllowed(request, allowed: 'GET');
      return;
    }
    final waitMs =
        int.tryParse(request.uri.queryParameters['waitMs'] ?? '0') ?? 0;
    final res = await textManager.handleStatusRequest(
      shareId: segments[0],
      offerSecret: request.headers.value('X-Offer-Secret'),
      waitMs: waitMs,
    );
    await _sendJson(
      request.response,
      statusCode: res.statusCode,
      body: res.body,
    );
  }

  Future<void> _handlePairingRoute(HttpRequest request, String path) async {
    final pairingManager = _pairingSessionManager;
    if (pairingManager == null) {
      await _sendJson(
        request.response,
        statusCode: HttpStatus.serviceUnavailable,
        body: <String, dynamic>{
          'errorCode': 'PAIRING_UNAVAILABLE',
          'error': 'Pairing service is not initialized.',
        },
      );
      return;
    }

    final body = await _readJsonBody(request);
    if (body == null) {
      await _sendJson(
        request.response,
        statusCode: HttpStatus.badRequest,
        body: <String, dynamic>{
          'errorCode': 'INVALID_JSON',
          'error': 'Request body must be a valid JSON object.',
        },
      );
      return;
    }

    final remoteAddress =
        request.connectionInfo?.remoteAddress ?? InternetAddress.loopbackIPv4;

    final PairingEndpointResult result;
    if (path == NetworkConstants.pairEndpoint) {
      result = pairingManager.initiateInboundPairing(
        body: body,
        remoteAddress: remoteAddress,
      );
    } else if (path == NetworkConstants.pairConfirmEndpoint) {
      result = await pairingManager.awaitOrCheckConfirmation(body: body);
    } else if (path == NetworkConstants.pairCompleteEndpoint) {
      result = await pairingManager.completeInboundPairing(body: body);
    } else {
      result = await pairingManager.handleInboundDisconnect(body: body);
    }

    await _sendJson(
      request.response,
      statusCode: result.statusCode,
      body: result.body,
    );
  }

  Future<void> _handleTransferRoute(
    HttpRequest request,
    String path,
    String method,
  ) async {
    final manager = _transferManager;
    if (manager == null) {
      await _sendJson(
        request.response,
        statusCode: HttpStatus.serviceUnavailable,
        body: <String, dynamic>{
          'errorCode': 'TRANSFER_UNAVAILABLE',
          'error': 'Transfer engine is not initialized.',
        },
      );
      return;
    }

    final remoteAddress =
        request.connectionInfo?.remoteAddress ?? InternetAddress.loopbackIPv4;

    if (path == NetworkConstants.transfersOfferEndpoint) {
      if (method != 'POST') {
        await _sendMethodNotAllowed(request, allowed: 'POST');
        return;
      }
      final body = await _readJsonBody(request);
      if (body == null) {
        await _sendJson(
          request.response,
          statusCode: HttpStatus.badRequest,
          body: <String, dynamic>{
            'errorCode': 'INVALID_JSON',
            'error': 'Offer body must be a JSON object.',
          },
        );
        return;
      }
      final result = await manager.handleIncomingOffer(
        body: body,
        remoteAddress: remoteAddress,
      );
      await _sendJson(
        request.response,
        statusCode: result.statusCode,
        body: result.body,
      );
      return;
    }

    // Parse `/api/v1/transfers/{id}/...`
    final subPath = path.substring(NetworkConstants.transfersBasePath.length);
    final segments = subPath.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.length < 2) {
      await _sendJson(
        request.response,
        statusCode: HttpStatus.notFound,
        body: <String, dynamic>{
          'errorCode': 'NOT_FOUND',
          'error': 'Unknown transfer endpoint.',
        },
      );
      return;
    }

    final transferId = segments[0];
    final action = segments[1];
    final authHeader = request.headers.value(HttpHeaders.authorizationHeader);
    final offerSecret = request.headers.value('X-Offer-Secret');

    if (segments.length == 2 && action == 'status') {
      if (method != 'GET') {
        await _sendMethodNotAllowed(request, allowed: 'GET');
        return;
      }
      final waitMs =
          int.tryParse(request.uri.queryParameters['waitMs'] ?? '0') ?? 0;
      final result = await manager.handleStatusRequest(
        transferId: transferId,
        offerSecret: offerSecret,
        authHeader: authHeader,
        waitMs: waitMs,
      );
      await _sendJson(
        request.response,
        statusCode: result.statusCode,
        body: result.body,
      );
      return;
    }

    if (segments.length == 2 && action == 'events') {
      if (method != 'GET') {
        await _sendMethodNotAllowed(request, allowed: 'GET');
        return;
      }
      await _handleSseEvents(
        request,
        manager,
        transferId,
        offerSecret,
        authHeader,
      );
      return;
    }

    if (segments.length == 2 &&
        (action == 'accept' ||
            action == 'decline' ||
            action == 'cancel' ||
            action == 'resume')) {
      if (method != 'POST') {
        await _sendMethodNotAllowed(request, allowed: 'POST');
        return;
      }

      // Require localhost/auth for control endpoints where appropriate.
      final TransferHttpResponse result;
      if (action == 'resume') {
        result = await manager.handleResumeOffsetsRequest(
          transferId: transferId,
          authHeader: authHeader,
        );
      } else if (action == 'cancel') {
        result = await manager.handleRemoteCancelRequest(
          transferId: transferId,
          authHeader: authHeader,
          offerSecret: offerSecret,
        );
      } else if (action == 'accept') {
        if (!remoteAddress.isLoopback && authHeader == null) {
          await _sendJson(
            request.response,
            statusCode: HttpStatus.forbidden,
            body: <String, dynamic>{
              'errorCode': 'FORBIDDEN',
              'error': 'Transfer acceptance must be confirmed locally.',
            },
          );
          return;
        }
        result = await manager.acceptIncomingTransfer(transferId);
      } else {
        if (!remoteAddress.isLoopback && authHeader == null) {
          await _sendJson(
            request.response,
            statusCode: HttpStatus.forbidden,
            body: <String, dynamic>{
              'errorCode': 'FORBIDDEN',
              'error': 'Transfer decline must be confirmed locally.',
            },
          );
          return;
        }
        result = await manager.declineIncomingTransfer(transferId);
      }

      await _sendJson(
        request.response,
        statusCode: result.statusCode,
        body: result.body,
      );
      return;
    }

    // `/api/v1/transfers/{id}/files/{fileId}`
    if (segments.length == 3 && action == 'files') {
      if (method != 'PUT') {
        await _sendMethodNotAllowed(request, allowed: 'PUT');
        return;
      }
      final fileId = segments[2];
      final offset =
          int.tryParse(request.headers.value('X-SimpleShare-Offset') ?? '0') ??
          0;
      final expectedSha256 = request.headers.value('X-SimpleShare-Sha256');
      final isGzipEncoded =
          request.headers.value('X-SimpleShare-Encoding')?.toLowerCase() ==
          'gzip';
      final result = await manager.handleIncomingFileUpload(
        transferId: transferId,
        fileId: fileId,
        authHeader: authHeader,
        offset: offset,
        bodyStream: request,
        expectedSha256: expectedSha256,
        isGzipEncoded: isGzipEncoded,
      );
      await _sendJson(
        request.response,
        statusCode: result.statusCode,
        body: result.body,
      );
      return;
    }

    // `/api/v1/transfers/{id}/files/{fileId}/verify`
    if (segments.length == 4 && action == 'files' && segments[3] == 'verify') {
      if (method != 'POST') {
        await _sendMethodNotAllowed(request, allowed: 'POST');
        return;
      }
      final fileId = segments[2];
      final body = await _readJsonBody(request) ?? <String, dynamic>{};
      final result = await manager.handleVerifyIncomingFile(
        transferId: transferId,
        fileId: fileId,
        authHeader: authHeader,
        body: body,
      );
      await _sendJson(
        request.response,
        statusCode: result.statusCode,
        body: result.body,
      );
      return;
    }

    await _sendJson(
      request.response,
      statusCode: HttpStatus.notFound,
      body: <String, dynamic>{
        'errorCode': 'NOT_FOUND',
        'error': 'Unknown transfer route.',
      },
    );
  }

  Future<void> _handleSseEvents(
    HttpRequest request,
    TransferManager manager,
    String transferId,
    String? offerSecret,
    String? authHeader,
  ) async {
    final check = await manager.handleStatusRequest(
      transferId: transferId,
      offerSecret: offerSecret,
      authHeader: authHeader,
    );
    if (check.statusCode != HttpStatus.ok) {
      await _sendJson(
        request.response,
        statusCode: check.statusCode,
        body: check.body,
      );
      return;
    }

    request.response.statusCode = HttpStatus.ok;
    request.response.headers.set(
      HttpHeaders.contentTypeHeader,
      'text/event-stream; charset=utf-8',
    );
    request.response.headers.set('Cache-Control', 'no-cache');
    request.response.bufferOutput = false;

    final sub = manager.sessionEvents(transferId).listen((session) {
      try {
        request.response.write(
          'data: ${jsonEncode(<String, dynamic>{'transferId': session.transferId, 'status': session.status.name, 'percentage': session.percentage, 'bytesTransferred': session.bytesTransferred, 'totalBytes': session.totalBytes})}\n\n',
        );
      } catch (_) {}
    });

    try {
      await request.response.done.timeout(
        const Duration(minutes: 5),
        onTimeout: () {},
      );
    } finally {
      await sub.cancel();
      try {
        await request.response.close();
      } catch (_) {}
    }
  }

  Future<Map<String, dynamic>?> _readJsonBody(HttpRequest request) async {
    try {
      final bytes = <int>[];
      await for (final chunk in request) {
        bytes.addAll(chunk);
        if (bytes.length > _maxJsonBodyBytes) {
          return null;
        }
      }
      if (bytes.isEmpty) return null;
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _sendMethodNotAllowed(
    HttpRequest request, {
    required String allowed,
  }) async {
    request.response.headers.set(HttpHeaders.allowHeader, allowed);
    await _sendJson(
      request.response,
      statusCode: HttpStatus.methodNotAllowed,
      body: <String, dynamic>{
        'errorCode': 'METHOD_NOT_ALLOWED',
        'error': 'Method not allowed',
        'allowed': allowed,
      },
    );
  }

  Future<void> _sendJson(
    HttpResponse response, {
    required int statusCode,
    required Map<String, dynamic> body,
  }) async {
    response.statusCode = statusCode;
    response.headers.contentType = ContentType.json;
    response.headers.set('Cache-Control', 'no-store');
    response.write(jsonEncode(body));
    await response.close();
  }
}
