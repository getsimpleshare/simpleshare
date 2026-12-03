import 'package:flutter/services.dart';
import 'package:simpleshare/core/platform/platform_info.dart';
import 'package:simpleshare/core/utils/app_logger.dart';

/// Manages the Android Wi-Fi multicast lock via a platform MethodChannel.
abstract interface class MulticastLockManager {
  Future<bool> acquire();
  Future<void> release();
  Future<bool> isHeld();
}

class AndroidMethodChannelMulticastLock implements MulticastLockManager {
  AndroidMethodChannelMulticastLock({
    PlatformInfo platformInfo = const DartPlatformInfo(),
    MethodChannel? channel,
  }) : _platformInfo = platformInfo,
       _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.simpleshare/network_platform';

  final PlatformInfo _platformInfo;
  final MethodChannel _channel;
  final AppLogger _logger = const AppLogger('MulticastLock');

  @override
  Future<bool> acquire() async {
    if (!_platformInfo.isAndroid) {
      return true;
    }
    try {
      final acquired = await _channel.invokeMethod<bool>(
        'acquireMulticastLock',
      );
      return acquired ?? false;
    } on PlatformException catch (error) {
      _logger.warning('Failed to acquire Android MulticastLock', error);
      return false;
    } on MissingPluginException {
      _logger.warning('Network platform channel unavailable in this context');
      return false;
    }
  }

  @override
  Future<void> release() async {
    if (!_platformInfo.isAndroid) {
      return;
    }
    try {
      await _channel.invokeMethod<bool>('releaseMulticastLock');
    } on PlatformException catch (error) {
      _logger.warning('Failed to release Android MulticastLock', error);
    } on MissingPluginException {
      // Ignore in widget/unit test environments without native Android host.
    }
  }

  @override
  Future<bool> isHeld() async {
    if (!_platformInfo.isAndroid) {
      return false;
    }
    try {
      final held = await _channel.invokeMethod<bool>('isMulticastLockHeld');
      return held ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
