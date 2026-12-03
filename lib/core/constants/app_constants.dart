/// Application-wide constants for SimpleShare.
class AppConstants {
  const AppConstants._();

  static const String appName = 'SimpleShare';
  static const String tagline = 'Share freely. Connect directly.';
  static const int protocolVersion = 1;

  static const List<String> defaultCapabilities = <String>[
    'file-transfer',
    'folder-transfer',
    'browser-sharing',
  ];

  static const String logoAssetPath = 'assets/branding/simpleshare_logo.png';
}
