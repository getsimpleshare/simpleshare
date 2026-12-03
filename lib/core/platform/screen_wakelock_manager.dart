import 'dart:ffi';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:simpleshare/core/platform/platform_info.dart';
import 'package:simpleshare/core/utils/app_logger.dart';

typedef _SetThreadExecutionStateNative = Uint32 Function(Uint32 esFlags);
typedef _SetThreadExecutionStateDart = int Function(int esFlags);

/// Keeps the device screen awake strictly during active file transfers and
/// releases the wake lock as soon as all transfers finish, pause, or cancel.
abstract interface class ScreenWakeLockManager {
  bool get isHeld;
  Future<void> acquire();
  Future<void> release();
}

/// Platform implementation supporting:
/// - **Android**: `WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON` via `MainActivity`
/// - **Windows**: Win32 `SetThreadExecutionState` (`ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED`)
class PlatformScreenWakeLockManager implements ScreenWakeLockManager {
  PlatformScreenWakeLockManager({
    PlatformInfo platformInfo = const DartPlatformInfo(),
    MethodChannel? channel,
  }) : _platformInfo = platformInfo,
       _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.simpleshare/network_platform';

  static const int _esSystemRequired = 0x00000001;
  static const int _esDisplayRequired = 0x00000002;
  static const int _esContinuous = 0x80000000;
  static const int _esKeepScreenAwake =
      _esContinuous | _esSystemRequired | _esDisplayRequired;

  static final _SetThreadExecutionStateDart? _winSetExecutionState =
      _lookupWin32ExecutionState();

  final PlatformInfo _platformInfo;
  final MethodChannel _channel;
  final AppLogger _logger = const AppLogger('ScreenWakeLock');
  bool _held = false;

  static _SetThreadExecutionStateDart? _lookupWin32ExecutionState() {
    if (!Platform.isWindows) return null;
    try {
      final kernel32 = DynamicLibrary.open('kernel32.dll');
      return kernel32.lookupFunction<
        _SetThreadExecutionStateNative,
        _SetThreadExecutionStateDart
      >('SetThreadExecutionState');
    } catch (_) {
      return null;
    }
  }

  @override
  bool get isHeld => _held;

  @override
  Future<void> acquire() async {
    if (_held) return;
    _held = true;
    await _applyPlatformState(keepAwake: true);
  }

  @override
  Future<void> release() async {
    if (!_held) return;
    _held = false;
    await _applyPlatformState(keepAwake: false);
  }

  Future<void> _applyPlatformState({required bool keepAwake}) async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    if (_platformInfo.isAndroid) {
      try {
        await _channel.invokeMethod<bool>('setKeepScreenOn', <String, dynamic>{
          'enabled': keepAwake,
        });
      } on PlatformException catch (error) {
        _logger.warning('Failed to update Android FLAG_KEEP_SCREEN_ON', error);
      } on MissingPluginException {
        // Ignore in headless/unit test environments.
      }
      return;
    }

    if (_platformInfo.isWindows) {
      final fn = _winSetExecutionState;
      if (fn != null) {
        try {
          fn(keepAwake ? _esKeepScreenAwake : _esContinuous);
        } catch (error) {
          _logger.warning(
            'Failed calling Win32 SetThreadExecutionState',
            error,
          );
        }
      }
    }
  }
}
