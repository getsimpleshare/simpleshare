import 'package:flutter/services.dart';
import 'package:simpleshare/core/platform/platform_info.dart';

/// Invokes Android's native system share sheet, incoming share intent bridge,
/// and SAF document opening via `MethodChannel`.
class AndroidShareHelper {
  AndroidShareHelper({
    PlatformInfo platformInfo = const DartPlatformInfo(),
    MethodChannel? channel,
    MethodChannel? fileChannel,
  }) : _platformInfo = platformInfo,
       _channel =
           channel ?? const MethodChannel('com.simpleshare/network_platform'),
       _fileChannel =
           fileChannel ?? const MethodChannel('com.simpleshare/file_platform');

  final PlatformInfo _platformInfo;
  final MethodChannel _channel;
  final MethodChannel _fileChannel;

  bool get isSupported => _platformInfo.isAndroid;

  Future<bool> shareText(
    String text, {
    String subject = 'SimpleShare Web',
  }) async {
    if (!_platformInfo.isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>(
        'shareText',
        <String, dynamic>{'text': text, 'subject': subject},
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<Map<String, dynamic>?> getPendingIncomingShare() async {
    if (!_platformInfo.isAndroid) return null;
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'getPendingIncomingShare',
      );
      return res;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<bool> openDocumentUri(String uri, {String? mimeType}) async {
    if (!_platformInfo.isAndroid) return false;
    try {
      final res = await _fileChannel.invokeMethod<bool>(
        'openDocumentUri',
        <String, dynamic>{'uri': uri, 'mimeType': mimeType},
      );
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
