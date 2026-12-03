import 'dart:io';

import 'package:simpleshare/shared/models/device_platform.dart';

/// Abstraction over runtime platform detection for testability.
abstract interface class PlatformInfo {
  DevicePlatform get currentPlatform;
  String get localHostname;
  bool get isAndroid;
  bool get isWindows;
  bool get supportsReusePort;
}

class DartPlatformInfo implements PlatformInfo {
  const DartPlatformInfo();

  @override
  DevicePlatform get currentPlatform {
    if (Platform.isAndroid) return DevicePlatform.android;
    if (Platform.isWindows) return DevicePlatform.windows;
    return DevicePlatform.unknown;
  }

  @override
  String get localHostname {
    try {
      return Platform.localHostname;
    } catch (_) {
      return '';
    }
  }

  @override
  bool get isAndroid => Platform.isAndroid;

  @override
  bool get isWindows => Platform.isWindows;

  @override
  bool get supportsReusePort =>
      Platform.isAndroid || Platform.isLinux || Platform.isMacOS;
}
