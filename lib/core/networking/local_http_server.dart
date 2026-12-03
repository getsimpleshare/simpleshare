import 'dart:async';
import 'dart:io';

import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/networking/local_http_router.dart';
import 'package:simpleshare/core/utils/app_logger.dart';

/// Manages the lifecycle of the local `dart:io` [HttpServer].
class LocalHttpServer {
  LocalHttpServer({required LocalHttpRouter router}) : _router = router;

  final LocalHttpRouter _router;
  final AppLogger _logger = const AppLogger('LocalHttpServer');

  HttpServer? _server;
  StreamSubscription<HttpRequest>? _subscription;

  bool get isRunning => _server != null;
  int? get port => _server?.port;

  /// Binds the server on [preferredPort], automatically falling back to an
  /// OS-assigned ephemeral port (`0`) if [preferredPort] is unavailable.
  Future<int> start({
    InternetAddress? bindAddress,
    int preferredPort = NetworkConstants.preferredHttpPort,
  }) async {
    final existing = _server;
    if (existing != null) {
      return existing.port;
    }

    final address = bindAddress ?? InternetAddress.anyIPv4;
    HttpServer bound;
    try {
      bound = await HttpServer.bind(address, preferredPort);
    } on SocketException catch (error) {
      if (preferredPort == 0) rethrow;
      _logger.warning(
        'Preferred HTTP port $preferredPort busy; falling back to ephemeral port',
        error,
      );
      bound = await HttpServer.bind(address, 0);
    }

    _server = bound;
    _subscription = bound.listen(
      _router.handleRequest,
      onError: (Object error, StackTrace stackTrace) {
        _logger.error('HTTP server stream error', error, stackTrace);
      },
      cancelOnError: false,
    );

    _logger.info(
      'HTTP server listening on ${bound.address.address}:${bound.port}',
    );
    return bound.port;
  }

  /// Gracefully closes the active [HttpServer] and releases its socket.
  Future<void> stop() async {
    final server = _server;
    _server = null;

    await _subscription?.cancel();
    _subscription = null;

    if (server != null) {
      await server.close(force: true);
      _logger.info('HTTP server stopped');
    }
  }
}
