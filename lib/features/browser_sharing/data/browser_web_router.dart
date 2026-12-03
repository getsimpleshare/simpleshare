import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/transfer/transfer_manager.dart';
import 'package:simpleshare/core/utils/app_logger.dart';
import 'package:simpleshare/features/browser_sharing/data/browser_security_guard.dart';
import 'package:simpleshare/features/browser_sharing/data/browser_session_manager.dart';
import 'package:simpleshare/shared/models/device_identity.dart';

typedef WebAssetLoader = Future<ByteData> Function(String assetKey);

/// Routes SimpleShare Web UI assets, session endpoints, WebSocket events,
/// and browser transfer endpoints onto the shared [TransferManager].
class BrowserWebRouter {
  BrowserWebRouter({
    required BrowserSessionManager sessionManager,
    required TransferManager transferManager,
    required DeviceIdentity Function() getIdentity,
    required int Function() getPort,
    required Future<Set<String>> Function() getAllowedHosts,
    WebAssetLoader? assetLoader,
    DateTime Function()? now,
  }) : _sessionManager = sessionManager,
       _transferManager = transferManager,
       _getIdentity = getIdentity,
       _getPort = getPort,
       _getAllowedHosts = getAllowedHosts,
       _assetLoader = assetLoader ?? rootBundle.load,
       _now = now ?? DateTime.now;

  static const int _maxJsonBytes = 4 * 1024 * 1024;

  static const Map<String, (String assetPath, String contentType)>
  _staticRoutes = <String, (String, String)>{
    '/': ('assets/web/index.html', 'text/html; charset=utf-8'),
    '/index.html': ('assets/web/index.html', 'text/html; charset=utf-8'),
    '/web/css/styles.css': (
      'assets/web/css/styles.css',
      'text/css; charset=utf-8',
    ),
    '/web/css/components.css': (
      'assets/web/css/components.css',
      'text/css; charset=utf-8',
    ),
    '/web/css/responsive.css': (
      'assets/web/css/responsive.css',
      'text/css; charset=utf-8',
    ),
    '/web/js/sha256.js': (
      'assets/web/js/sha256.js',
      'application/javascript; charset=utf-8',
    ),
    '/web/js/api.js': (
      'assets/web/js/api.js',
      'application/javascript; charset=utf-8',
    ),
    '/web/js/session.js': (
      'assets/web/js/session.js',
      'application/javascript; charset=utf-8',
    ),
    '/web/js/events.js': (
      'assets/web/js/events.js',
      'application/javascript; charset=utf-8',
    ),
    '/web/js/transfers.js': (
      'assets/web/js/transfers.js',
      'application/javascript; charset=utf-8',
    ),
    '/web/js/ui.js': (
      'assets/web/js/ui.js',
      'application/javascript; charset=utf-8',
    ),
    '/web/js/app.js': (
      'assets/web/js/app.js',
      'application/javascript; charset=utf-8',
    ),
    '/web/assets/logo.png': ('assets/web/assets/logo.png', 'image/png'),
  };

  final BrowserSessionManager _sessionManager;
  final TransferManager _transferManager;
  final DeviceIdentity Function() _getIdentity;
  final int Function() _getPort;
  final Future<Set<String>> Function() _getAllowedHosts;
  final WebAssetLoader _assetLoader;
  final DateTime Function() _now;
  final AppLogger _logger = const AppLogger('BrowserWebRouter');

  bool canHandle(String path) {
    return _staticRoutes.containsKey(path) ||
        path.startsWith('/web/') ||
        path.startsWith(NetworkConstants.webApiBasePath);
  }

  Future<void> handleRequest(HttpRequest request) async {
    final path = request.uri.path;
    final method = request.method.toUpperCase();

    final allowedHosts = await _getAllowedHosts();
    final port = _getPort();

    if (!BrowserSecurityGuard.isValidHostHeader(
      request,
      serverPort: port,
      allowedHosts: allowedHosts,
    )) {
      await _sendJson(
        request.response,
        statusCode: HttpStatus.forbidden,
        body: <String, dynamic>{
          'errorCode': 'INVALID_HOST',
          'error': 'Host header validation failed.',
        },
      );
      return;
    }

    if (!BrowserSecurityGuard.isAllowedOrigin(
      request,
      serverPort: port,
      allowedHosts: allowedHosts,
    )) {
      await _sendJson(
        request.response,
        statusCode: HttpStatus.forbidden,
        body: <String, dynamic>{
          'errorCode': 'ORIGIN_NOT_ALLOWED',
          'error': 'Cross-origin requests are not permitted.',
        },
      );
      return;
    }

    // Static web frontend files
    final staticEntry = _staticRoutes[path];
    if (staticEntry != null) {
      if (method != 'GET') {
        await _sendJson(
          request.response,
          statusCode: HttpStatus.methodNotAllowed,
          body: <String, dynamic>{'errorCode': 'METHOD_NOT_ALLOWED'},
        );
        return;
      }
      await _serveStaticAsset(request.response, staticEntry.$1, staticEntry.$2);
      return;
    }

    if (path.startsWith('/web/')) {
      await _sendJson(
        request.response,
        statusCode: HttpStatus.notFound,
        body: <String, dynamic>{
          'errorCode': 'NOT_FOUND',
          'error': 'Asset not found.',
        },
      );
      return;
    }

    if (path == NetworkConstants.webSessionEndpoint) {
      if (method != 'GET') {
        await _sendMethodNotAllowed(request, 'GET');
        return;
      }
      await _handleGetSession(request);
      return;
    }

    if (path == NetworkConstants.webSessionConnectEndpoint) {
      if (method != 'POST') {
        await _sendMethodNotAllowed(request, 'POST');
        return;
      }
      await _handleConnectSession(request);
      return;
    }

    if (path == NetworkConstants.webSessionDisconnectEndpoint) {
      if (method != 'POST') {
        await _sendMethodNotAllowed(request, 'POST');
        return;
      }
      await _handleDisconnectSession(request);
      return;
    }

    if (path == NetworkConstants.webEventsEndpoint) {
      if (method != 'GET') {
        await _sendMethodNotAllowed(request, 'GET');
        return;
      }
      await _handleWebSocketEvents(request);
      return;
    }

    if (path.startsWith(NetworkConstants.webTransfersBasePath)) {
      await _handleWebTransferRoute(request, path, method);
      return;
    }

    await _sendJson(
      request.response,
      statusCode: HttpStatus.notFound,
      body: <String, dynamic>{'errorCode': 'NOT_FOUND', 'error': 'Not found.'},
    );
  }

  Future<void> _serveStaticAsset(
    HttpResponse response,
    String assetPath,
    String contentType,
  ) async {
    try {
      final data = await _assetLoader(assetPath);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      response.statusCode = HttpStatus.ok;
      response.headers.set(HttpHeaders.contentTypeHeader, contentType);
      response.headers.set('Cache-Control', 'no-store');
      response.headers.set('X-Content-Type-Options', 'nosniff');
      response.headers.set('X-Frame-Options', 'DENY');
      response.add(bytes);
      await response.close();
    } catch (error) {
      _logger.warning('Missing web asset $assetPath', error);
      await _sendJson(
        response,
        statusCode: HttpStatus.notFound,
        body: <String, dynamic>{'errorCode': 'ASSET_NOT_FOUND'},
      );
    }
  }

  Future<void> _handleGetSession(HttpRequest request) async {
    final session = _sessionManager.activeSession;
    final host = _getIdentity();

    final auth = _sessionManager.authorizeRequest(request, requireCsrf: false);
    await _sendJson(
      request.response,
      statusCode: HttpStatus.ok,
      body: <String, dynamic>{
        'active': session != null && session.isActive(_now()),
        'authenticated': auth.isAuthorized,
        if (auth.client != null) 'clientId': auth.client!.clientId,
        if (auth.client != null) 'clientName': auth.client!.clientName,
        if (session != null)
          'expiresAt': session.expiresAt.toUtc().millisecondsSinceEpoch,
        'host': <String, dynamic>{
          'deviceId': host.deviceId,
          'deviceName': host.deviceName,
          'platform': host.platform.wireValue,
          'protocolVersion': host.protocolVersion,
        },
      },
    );
  }

  Future<void> _handleConnectSession(HttpRequest request) async {
    final body = await _readJsonBody(request);
    if (body == null) {
      await _sendJson(
        request.response,
        statusCode: HttpStatus.badRequest,
        body: <String, dynamic>{
          'errorCode': 'INVALID_JSON',
          'error': 'Invalid JSON payload.',
        },
      );
      return;
    }

    final remoteIp =
        request.connectionInfo?.remoteAddress.address ?? '127.0.0.1';
    final userAgent = request.headers.value(HttpHeaders.userAgentHeader);

    final result = _sessionManager.connectClient(
      body: body,
      remoteIp: remoteIp,
      userAgent: userAgent,
    );
    await _sendJson(
      request.response,
      statusCode: result.statusCode,
      body: result.body,
    );
  }

  Future<void> _handleDisconnectSession(HttpRequest request) async {
    final auth = _sessionManager.authorizeRequest(request, requireCsrf: true);
    if (!auth.isAuthorized) {
      await _sendJson(
        request.response,
        statusCode: auth.statusCode,
        body: <String, dynamic>{
          'errorCode': auth.errorCode,
          'error': auth.errorMessage,
        },
      );
      return;
    }

    await _transferManager.cancelBrowserClientTransfers(auth.client!.clientId);
    await _sessionManager.disconnectClient(auth.client!.clientId);
    await _sendJson(
      request.response,
      statusCode: HttpStatus.ok,
      body: <String, dynamic>{'status': 'disconnected'},
    );
  }

  Future<void> _handleWebSocketEvents(HttpRequest request) async {
    final auth = _sessionManager.authorizeRequest(request, requireCsrf: false);
    if (!auth.isAuthorized) {
      await _sendJson(
        request.response,
        statusCode: auth.statusCode,
        body: <String, dynamic>{
          'errorCode': auth.errorCode,
          'error': auth.errorMessage,
        },
      );
      return;
    }

    if (!WebSocketTransformer.isUpgradeRequest(request)) {
      await _sendJson(
        request.response,
        statusCode: HttpStatus.badRequest,
        body: <String, dynamic>{
          'errorCode': 'WEBSOCKET_REQUIRED',
          'error': 'Expected WebSocket upgrade request.',
        },
      );
      return;
    }

    final socket = await WebSocketTransformer.upgrade(request);
    _sessionManager.attachWebSocket(auth.client!.clientId, socket);
    _sessionManager.sendEventToClient(auth.client!.clientId, <String, dynamic>{
      'type': 'connected',
      'clientId': auth.client!.clientId,
      'clientName': auth.client!.clientName,
    });
  }

  Future<void> _handleWebTransferRoute(
    HttpRequest request,
    String path,
    String method,
  ) async {
    final isDownloadGet = method == 'GET' && path.contains('/files/');
    final requireCsrf = method != 'GET';

    final auth = _sessionManager.authorizeRequest(
      request,
      requireCsrf: requireCsrf,
    );
    if (!auth.isAuthorized) {
      await _sendJson(
        request.response,
        statusCode: auth.statusCode,
        body: <String, dynamic>{
          'errorCode': auth.errorCode,
          'error': auth.errorMessage,
        },
      );
      return;
    }

    final client = auth.client!;

    if (path == NetworkConstants.webTransfersOfferEndpoint) {
      if (method != 'POST') {
        await _sendMethodNotAllowed(request, 'POST');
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

      // Enforce authenticated browser identity rather than trusting client claims.
      final sanitizedOffer = <String, dynamic>{
        'protocolVersion': body['protocolVersion'],
        'transferId': body['transferId'],
        'senderDeviceId': client.clientId,
        'senderDeviceName': client.clientName,
        'senderPlatform': 'web',
        'senderHttpPort': _getPort(),
        'manifest': body['manifest'],
      };

      final remoteAddress =
          request.connectionInfo?.remoteAddress ?? InternetAddress.loopbackIPv4;
      final res = await _transferManager.handleIncomingOffer(
        body: sanitizedOffer,
        remoteAddress: remoteAddress,
        browserClientId: client.clientId,
      );
      await _sendJson(
        request.response,
        statusCode: res.statusCode,
        body: res.body,
      );
      return;
    }

    final subPath = path.substring(
      NetworkConstants.webTransfersBasePath.length,
    );
    final segments = subPath.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.length < 2) {
      await _sendJson(
        request.response,
        statusCode: HttpStatus.notFound,
        body: <String, dynamic>{'errorCode': 'NOT_FOUND'},
      );
      return;
    }

    final transferId = segments[0];
    final action = segments[1];

    if (!_transferManager.isOwnedByBrowserClient(
      transferId: transferId,
      clientId: client.clientId,
    )) {
      await _sendJson(
        request.response,
        statusCode: HttpStatus.forbidden,
        body: <String, dynamic>{
          'errorCode': 'FORBIDDEN_TRANSFER',
          'error': 'Transfer does not belong to this browser session.',
        },
      );
      return;
    }

    if (segments.length == 2 && action == 'status') {
      if (method != 'GET') {
        await _sendMethodNotAllowed(request, 'GET');
        return;
      }
      final session = _transferManager.currentState.findSession(transferId);
      if (session == null) {
        await _sendJson(
          request.response,
          statusCode: HttpStatus.notFound,
          body: <String, dynamic>{'errorCode': 'TRANSFER_NOT_FOUND'},
        );
        return;
      }
      final uploadToken = _transferManager.getApprovedUploadTokenForBrowser(
        transferId: transferId,
        clientId: client.clientId,
      );
      await _sendJson(
        request.response,
        statusCode: HttpStatus.ok,
        body: <String, dynamic>{
          'transferId': transferId,
          'status': session.status.name,
          'uploadToken': ?uploadToken,
          'errorMessage': ?session.errorMessage,
        },
      );
      return;
    }

    if (segments.length == 2 && action == 'accept') {
      if (method != 'POST') {
        await _sendMethodNotAllowed(request, 'POST');
        return;
      }
      final res = await _transferManager.acceptBrowserDownloadTransfer(
        transferId: transferId,
        browserClientId: client.clientId,
      );
      await _sendJson(
        request.response,
        statusCode: res.statusCode,
        body: res.body,
      );
      return;
    }

    if (segments.length == 2 && action == 'decline') {
      if (method != 'POST') {
        await _sendMethodNotAllowed(request, 'POST');
        return;
      }
      final res = await _transferManager.declineBrowserDownloadTransfer(
        transferId: transferId,
        browserClientId: client.clientId,
      );
      await _sendJson(
        request.response,
        statusCode: res.statusCode,
        body: res.body,
      );
      return;
    }

    if (segments.length == 2 && action == 'cancel') {
      if (method != 'POST') {
        await _sendMethodNotAllowed(request, 'POST');
        return;
      }
      await _transferManager.cancelTransfer(transferId, notifyPeer: false);
      await _sendJson(
        request.response,
        statusCode: HttpStatus.ok,
        body: <String, dynamic>{'status': 'cancelled'},
      );
      return;
    }

    if (segments.length == 2 && action == 'resume') {
      if (method != 'POST') {
        await _sendMethodNotAllowed(request, 'POST');
        return;
      }
      final uploadToken = _transferManager.getApprovedUploadTokenForBrowser(
        transferId: transferId,
        clientId: client.clientId,
      );
      final res = await _transferManager.handleResumeOffsetsRequest(
        transferId: transferId,
        authHeader: uploadToken == null ? null : 'Bearer $uploadToken',
      );
      await _sendJson(
        request.response,
        statusCode: res.statusCode,
        body: res.body,
      );
      return;
    }

    // `/api/v1/web/transfers/{id}/files/{fileId}` (PUT upload or GET download)
    if (segments.length == 3 && action == 'files') {
      final fileId = segments[2];
      if (method == 'PUT') {
        final uploadToken = _transferManager.getApprovedUploadTokenForBrowser(
          transferId: transferId,
          clientId: client.clientId,
        );
        if (uploadToken == null) {
          await _sendJson(
            request.response,
            statusCode: HttpStatus.forbidden,
            body: <String, dynamic>{
              'errorCode': 'NOT_APPROVED',
              'error': 'Transfer has not been approved by host.',
            },
          );
          return;
        }
        final offset =
            int.tryParse(
              request.headers.value('X-SimpleShare-Offset') ?? '0',
            ) ??
            0;
        final expectedSha256 = request.headers.value('X-SimpleShare-Sha256');
        final res = await _transferManager.handleIncomingFileUpload(
          transferId: transferId,
          fileId: fileId,
          authHeader: 'Bearer $uploadToken',
          offset: offset,
          bodyStream: request,
          expectedSha256: expectedSha256,
        );
        await _sendJson(
          request.response,
          statusCode: res.statusCode,
          body: res.body,
        );
        return;
      }

      if (isDownloadGet) {
        final offset = _parseRangeStart(request.headers.value('range'));
        await _transferManager.streamOutgoingFileForBrowser(
          transferId: transferId,
          fileId: fileId,
          browserClientId: client.clientId,
          response: request.response,
          offset: offset,
        );
        return;
      }

      await _sendMethodNotAllowed(request, 'GET, PUT');
      return;
    }

    // `/api/v1/web/transfers/{id}/files/{fileId}/verify` (upload integrity)
    if (segments.length == 4 && action == 'files' && segments[3] == 'verify') {
      if (method != 'POST') {
        await _sendMethodNotAllowed(request, 'POST');
        return;
      }
      final fileId = segments[2];
      final uploadToken = _transferManager.getApprovedUploadTokenForBrowser(
        transferId: transferId,
        clientId: client.clientId,
      );
      final body = await _readJsonBody(request) ?? <String, dynamic>{};
      final res = await _transferManager.handleVerifyIncomingFile(
        transferId: transferId,
        fileId: fileId,
        authHeader: uploadToken == null ? null : 'Bearer $uploadToken',
        body: body,
      );
      await _sendJson(
        request.response,
        statusCode: res.statusCode,
        body: res.body,
      );
      return;
    }

    // `/api/v1/web/transfers/{id}/files/{fileId}/ack` (download integrity ack)
    if (segments.length == 4 && action == 'files' && segments[3] == 'ack') {
      if (method != 'POST') {
        await _sendMethodNotAllowed(request, 'POST');
        return;
      }
      final fileId = segments[2];
      final body = await _readJsonBody(request) ?? <String, dynamic>{};
      final res = await _transferManager.acknowledgeBrowserDownload(
        transferId: transferId,
        fileId: fileId,
        browserClientId: client.clientId,
        clientSha256: body['sha256'] as String?,
      );
      await _sendJson(
        request.response,
        statusCode: res.statusCode,
        body: res.body,
      );
      return;
    }

    await _sendJson(
      request.response,
      statusCode: HttpStatus.notFound,
      body: <String, dynamic>{'errorCode': 'NOT_FOUND'},
    );
  }

  int _parseRangeStart(String? rangeHeader) {
    if (rangeHeader == null) return 0;
    final match = RegExp(r'^bytes=(\d+)-').firstMatch(rangeHeader.trim());
    if (match == null) return 0;
    return int.tryParse(match.group(1) ?? '0') ?? 0;
  }

  Future<Map<String, dynamic>?> _readJsonBody(HttpRequest request) async {
    try {
      final bytes = <int>[];
      await for (final chunk in request) {
        bytes.addAll(chunk);
        if (bytes.length > _maxJsonBytes) return null;
      }
      if (bytes.isEmpty) return null;
      final decoded = jsonDecode(utf8.decode(bytes));
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _sendMethodNotAllowed(
    HttpRequest request,
    String allowed,
  ) async {
    request.response.headers.set(HttpHeaders.allowHeader, allowed);
    await _sendJson(
      request.response,
      statusCode: HttpStatus.methodNotAllowed,
      body: <String, dynamic>{
        'errorCode': 'METHOD_NOT_ALLOWED',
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
    response.headers.set('X-Content-Type-Options', 'nosniff');
    response.write(jsonEncode(body));
    await response.close();
  }
}
