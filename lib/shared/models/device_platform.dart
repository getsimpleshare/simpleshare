/// Supported device platforms in the SimpleShare protocol.
enum DevicePlatform {
  android('android', 'Android'),
  windows('windows', 'Windows'),
  web('web', 'Browser'),
  unknown('unknown', 'Unknown');

  const DevicePlatform(this.wireValue, this.displayName);

  final String wireValue;
  final String displayName;

  static DevicePlatform fromWireValue(String? value) {
    final normalized = value?.trim().toLowerCase();
    for (final platform in DevicePlatform.values) {
      if (platform.wireValue == normalized) {
        return platform;
      }
    }
    return DevicePlatform.unknown;
  }
}
