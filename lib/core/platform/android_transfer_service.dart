import 'package:flutter/services.dart';
import 'package:simpleshare/core/platform/platform_info.dart';

/// Controls the Android foreground transfer notification and Wi-Fi lock
/// during active long-running transfers.
class AndroidTransferService {
  AndroidTransferService({
    PlatformInfo platformInfo = const DartPlatformInfo(),
    MethodChannel? channel,
  }) : _platformInfo = platformInfo,
       _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.simpleshare/transfer_service';

  final PlatformInfo _platformInfo;
  final MethodChannel _channel;

  void setCancelHandler(void Function(String? transferId) onCancel) {
    if (!_platformInfo.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onCancelTransfer') {
        final args = call.arguments as Map<dynamic, dynamic>?;
        onCancel(args?['transferId'] as String?);
      }
    });
  }

  Future<void> startOrUpdate({
    required String transferId,
    required String title,
    required String text,
    required int progressPercent,
  }) async {
    if (!_platformInfo.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('startOrUpdate', <String, dynamic>{
        'transferId': transferId,
        'title': title,
        'text': text,
        'progress': progressPercent.clamp(0, 100),
      });
    } on MissingPluginException {
      // Ignored in tests without native Android host.
    }
  }

  Future<void> stop() async {
    if (!_platformInfo.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('stop');
    } on MissingPluginException {
      // Ignored in tests without native Android host.
    }
  }
}
