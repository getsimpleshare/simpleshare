import 'dart:io';

/// Enforces Host header, same-origin, and local-network checks for SimpleShare Web.
class BrowserSecurityGuard {
  const BrowserSecurityGuard._();

  /// Validates the HTTP `Host` header against bound local addresses and [serverPort]
  /// to prevent DNS rebinding attacks.
  static bool isValidHostHeader(
    HttpRequest request, {
    required int serverPort,
    required Set<String> allowedHosts,
  }) {
    final hostHeader = request.headers.value(HttpHeaders.hostHeader);
    if (hostHeader == null || hostHeader.trim().isEmpty) return false;

    final parsed = _parseHostAndPort(hostHeader.trim());
    if (parsed == null) return false;

    final (host, port) = parsed;
    if (port != null && port != serverPort) return false;

    return _isAllowedHost(host, allowedHosts);
  }

  /// Validates that any `Origin` header (when supplied by a browser) matches
  /// this local HTTP server origin strictly. Never permits wildcard CORS.
  static bool isAllowedOrigin(
    HttpRequest request, {
    required int serverPort,
    required Set<String> allowedHosts,
  }) {
    final origin = request.headers.value('origin');
    if (origin == null || origin.trim().isEmpty) {
      return true;
    }

    final uri = Uri.tryParse(origin.trim());
    if (uri == null || uri.scheme != 'http') return false;
    final port = uri.hasPort ? uri.port : 80;
    if (port != serverPort) return false;

    return _isAllowedHost(uri.host, allowedHosts);
  }

  static bool _isAllowedHost(String host, Set<String> allowedHosts) {
    final lower = host.toLowerCase();
    if (lower == 'localhost' || lower == '127.0.0.1') return true;
    return allowedHosts.contains(lower);
  }

  static (String, int?)? _parseHostAndPort(String value) {
    final colonIndex = value.lastIndexOf(':');
    if (colonIndex < 0) return (value, null);
    final host = value.substring(0, colonIndex);
    final portStr = value.substring(colonIndex + 1);
    final port = int.tryParse(portStr);
    if (host.isEmpty || port == null) return null;
    return (host, port);
  }

  static String deriveClientLabel(String? userAgent) {
    final ua = (userAgent ?? '').toLowerCase();
    final browser = ua.contains('edg/')
        ? 'Edge'
        : ua.contains('chrome/') || ua.contains('crios/')
        ? 'Chrome'
        : ua.contains('firefox/')
        ? 'Firefox'
        : ua.contains('safari/')
        ? 'Safari'
        : 'Browser';

    final os = ua.contains('android')
        ? 'Android'
        : ua.contains('windows')
        ? 'Windows'
        : ua.contains('iphone') || ua.contains('ipad')
        ? 'iOS'
        : ua.contains('macintosh') || ua.contains('mac os')
        ? 'macOS'
        : ua.contains('linux')
        ? 'Linux'
        : 'Device';

    return '$browser on $os';
  }
}
