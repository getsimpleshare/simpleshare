import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/constants/app_constants.dart';
import 'package:simpleshare/core/platform/platform_info.dart';
import 'package:simpleshare/core/utils/uuid_generator.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

/// Persists and provides the local device's SimpleShare identity.
class DeviceIdentityRepository {
  DeviceIdentityRepository({
    required SharedPreferences preferences,
    PlatformInfo platformInfo = const DartPlatformInfo(),
    UuidGenerator? uuidGenerator,
  }) : _preferences = preferences,
       _platformInfo = platformInfo,
       _uuidGenerator = uuidGenerator ?? UuidGenerator();

  static const String _deviceIdKey = 'simpleshare.device_id';
  static const String _deviceNameKey = 'simpleshare.device_name';
  static const int maxDeviceNameLength = 64;

  final SharedPreferences _preferences;
  final PlatformInfo _platformInfo;
  final UuidGenerator _uuidGenerator;

  Future<DeviceIdentity> loadIdentity() async {
    var deviceId = _preferences.getString(_deviceIdKey)?.trim() ?? '';
    if (deviceId.isEmpty) {
      deviceId = _uuidGenerator.generateV4();
      await _preferences.setString(_deviceIdKey, deviceId);
    }

    var deviceName = _preferences.getString(_deviceNameKey)?.trim() ?? '';
    if (deviceName.isEmpty) {
      deviceName = _buildDefaultDeviceName();
      await _preferences.setString(_deviceNameKey, deviceName);
    }

    return DeviceIdentity(
      deviceId: deviceId,
      deviceName: deviceName,
      platform: _platformInfo.currentPlatform,
      protocolVersion: AppConstants.protocolVersion,
      capabilities: List<String>.unmodifiable(AppConstants.defaultCapabilities),
    );
  }

  Future<DeviceIdentity> updateDeviceName(
    DeviceIdentity current,
    String rawName,
  ) async {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(
        rawName,
        'rawName',
        'Device name cannot be empty.',
      );
    }
    final sanitized = trimmed.length > maxDeviceNameLength
        ? trimmed.substring(0, maxDeviceNameLength)
        : trimmed;
    await _preferences.setString(_deviceNameKey, sanitized);
    return current.copyWith(deviceName: sanitized);
  }

  String _buildDefaultDeviceName() {
    var host = _platformInfo.localHostname.trim();
    if (host.toLowerCase().endsWith('.local')) {
      host = host.substring(0, host.length - 6).trim();
    }
    if (host.isNotEmpty && host.toLowerCase() != 'localhost') {
      return host.length > maxDeviceNameLength
          ? host.substring(0, maxDeviceNameLength)
          : host;
    }

    return switch (_platformInfo.currentPlatform) {
      DevicePlatform.windows => 'My Windows PC',
      DevicePlatform.android => 'My Android Device',
      DevicePlatform.web => 'Browser Device',
      DevicePlatform.unknown => 'SimpleShare Device',
    };
  }
}
