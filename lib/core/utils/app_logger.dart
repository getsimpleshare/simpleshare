import 'package:flutter/foundation.dart';

/// Minimal debug logger for networking and lifecycle diagnostics.
class AppLogger {
  const AppLogger(this.scope);

  final String scope;

  void info(String message) {
    debugPrint('[$scope] $message');
  }

  void warning(String message, [Object? error]) {
    final suffix = error == null ? '' : ' ($error)';
    debugPrint('[$scope] WARN: $message$suffix');
  }

  void error(String message, [Object? error, StackTrace? stackTrace]) {
    final suffix = error == null ? '' : ' ($error)';
    debugPrint('[$scope] ERROR: $message$suffix');
    if (stackTrace != null && kDebugMode) {
      debugPrint(stackTrace.toString());
    }
  }
}
