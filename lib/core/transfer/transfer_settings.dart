import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/constants/network_constants.dart';

/// User-configurable performance, localization, and reliability settings persisted locally.
@immutable
class TransferSettings {
  const TransferSettings({
    this.maxConcurrentFiles = NetworkConstants.maxConcurrentFilesPerTransfer,
    this.chunkSizeBytes = NetworkConstants.defaultStreamChunkBytes,
    this.smartCompressionEnabled = false,
    this.notificationsEnabled = true,
    this.browserSessionMinutes = 30,
    this.localeCode = 'system',
    this.themeMode = 'system',
    this.windowsStartOnLogin = false,
  });

  final int maxConcurrentFiles;
  final int chunkSizeBytes;
  final bool smartCompressionEnabled;
  final bool notificationsEnabled;
  final int browserSessionMinutes;

  /// `'system'`, `'en'`, or `'hi'`.
  final String localeCode;

  /// `'system'`, `'light'`, or `'dark'`.
  final String themeMode;
  final bool windowsStartOnLogin;

  Duration get browserSessionTtl => Duration(minutes: browserSessionMinutes);

  TransferSettings copyWith({
    int? maxConcurrentFiles,
    int? chunkSizeBytes,
    bool? smartCompressionEnabled,
    bool? notificationsEnabled,
    int? browserSessionMinutes,
    String? localeCode,
    String? themeMode,
    bool? windowsStartOnLogin,
  }) {
    return TransferSettings(
      maxConcurrentFiles: maxConcurrentFiles ?? this.maxConcurrentFiles,
      chunkSizeBytes: chunkSizeBytes ?? this.chunkSizeBytes,
      smartCompressionEnabled:
          smartCompressionEnabled ?? this.smartCompressionEnabled,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      browserSessionMinutes:
          browserSessionMinutes ?? this.browserSessionMinutes,
      localeCode: localeCode ?? this.localeCode,
      themeMode: themeMode ?? this.themeMode,
      windowsStartOnLogin: windowsStartOnLogin ?? this.windowsStartOnLogin,
    );
  }
}

class TransferSettingsRepository {
  TransferSettingsRepository({required SharedPreferences preferences})
    : _preferences = preferences;

  static const String _concurrencyKey = 'simpleshare.settings.max_concurrency';
  static const String _chunkSizeKey = 'simpleshare.settings.chunk_size_bytes';
  static const String _compressionKey =
      'simpleshare.settings.smart_compression';
  static const String _notificationsKey =
      'simpleshare.settings.transfer_notifications';
  static const String _browserTtlKey =
      'simpleshare.settings.browser_session_minutes';
  static const String _localeKey = 'simpleshare.settings.locale_code';
  static const String _themeModeKey = 'simpleshare.settings.theme_mode';
  static const String _windowsStartupKey =
      'simpleshare.settings.windows_start_on_login';

  final SharedPreferences _preferences;

  TransferSettings load() {
    final concurrency =
        (_preferences.getInt(_concurrencyKey) ??
                NetworkConstants.maxConcurrentFilesPerTransfer)
            .clamp(1, 8);
    final chunkSize =
        _preferences.getInt(_chunkSizeKey) ??
        NetworkConstants.defaultStreamChunkBytes;
    final safeChunk = switch (chunkSize) {
      262144 || 524288 || 1048576 => chunkSize,
      _ => NetworkConstants.defaultStreamChunkBytes,
    };
    final compression = _preferences.getBool(_compressionKey) ?? false;
    final notifications = _preferences.getBool(_notificationsKey) ?? true;
    final ttlMin = (_preferences.getInt(_browserTtlKey) ?? 30).clamp(5, 120);
    final rawLocale = _preferences.getString(_localeKey) ?? 'system';
    final locale = switch (rawLocale) {
      'en' || 'hi' || 'system' => rawLocale,
      _ => 'system',
    };
    final rawTheme = _preferences.getString(_themeModeKey) ?? 'system';
    final themeMode = switch (rawTheme) {
      'light' || 'dark' || 'system' => rawTheme,
      _ => 'system',
    };
    final startup = _preferences.getBool(_windowsStartupKey) ?? false;

    return TransferSettings(
      maxConcurrentFiles: concurrency,
      chunkSizeBytes: safeChunk,
      smartCompressionEnabled: compression,
      notificationsEnabled: notifications,
      browserSessionMinutes: ttlMin,
      localeCode: locale,
      themeMode: themeMode,
      windowsStartOnLogin: startup,
    );
  }

  Future<void> save(TransferSettings settings) async {
    await _preferences.setInt(_concurrencyKey, settings.maxConcurrentFiles);
    await _preferences.setInt(_chunkSizeKey, settings.chunkSizeBytes);
    await _preferences.setBool(
      _compressionKey,
      settings.smartCompressionEnabled,
    );
    await _preferences.setBool(
      _notificationsKey,
      settings.notificationsEnabled,
    );
    await _preferences.setInt(_browserTtlKey, settings.browserSessionMinutes);
    await _preferences.setString(_localeKey, settings.localeCode);
    await _preferences.setString(_themeModeKey, settings.themeMode);
    await _preferences.setBool(
      _windowsStartupKey,
      settings.windowsStartOnLogin,
    );
  }
}
