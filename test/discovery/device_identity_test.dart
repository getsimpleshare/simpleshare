import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/constants/app_constants.dart';
import 'package:simpleshare/core/platform/platform_info.dart';
import 'package:simpleshare/features/devices/device_identity_repository.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

class _FakePlatformInfo implements PlatformInfo {
  _FakePlatformInfo({
    required this.currentPlatform,
    required this.localHostname,
  });

  @override
  final DevicePlatform currentPlatform;

  @override
  final String localHostname;

  @override
  bool get isAndroid => currentPlatform == DevicePlatform.android;

  @override
  bool get isWindows => currentPlatform == DevicePlatform.windows;

  @override
  bool get supportsReusePort => isAndroid;
}

void main() {
  group('DeviceIdentityRepository', () {
    test('generates and persists a stable deviceId across loads', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = DeviceIdentityRepository(
        preferences: prefs,
        platformInfo: _FakePlatformInfo(
          currentPlatform: DevicePlatform.windows,
          localHostname: 'Studio-PC.local',
        ),
      );

      final first = await repo.loadIdentity();
      final second = await repo.loadIdentity();

      expect(first.deviceId, isNotEmpty);
      expect(second.deviceId, equals(first.deviceId));
      expect(first.deviceName, equals('Studio-PC'));
      expect(first.platform, equals(DevicePlatform.windows));
      expect(first.protocolVersion, equals(AppConstants.protocolVersion));
      expect(first.capabilities, equals(AppConstants.defaultCapabilities));
    });

    test(
      'falls back to platform default name when hostname is localhost',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final repo = DeviceIdentityRepository(
          preferences: prefs,
          platformInfo: _FakePlatformInfo(
            currentPlatform: DevicePlatform.android,
            localHostname: 'localhost',
          ),
        );

        final identity = await repo.loadIdentity();
        expect(identity.deviceName, isNot('My Android Device'));
        expect(identity.deviceName.toLowerCase(), isNot('localhost'));
        expect(identity.deviceName.split(' ').length, equals(2));
        expect(identity.platform, equals(DevicePlatform.android));
      },
    );

    test(
      'updates and persists device display name and rejects blank names',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final repo = DeviceIdentityRepository(
          preferences: prefs,
          platformInfo: _FakePlatformInfo(
            currentPlatform: DevicePlatform.windows,
            localHostname: 'DevBox',
          ),
        );

        final initial = await repo.loadIdentity();
        final renamed = await repo.updateDeviceName(
          initial,
          '  Abhay Desktop  ',
        );
        expect(renamed.deviceName, equals('Abhay Desktop'));

        final reloaded = await repo.loadIdentity();
        expect(reloaded.deviceName, equals('Abhay Desktop'));
        expect(reloaded.deviceId, equals(initial.deviceId));

        await expectLater(
          repo.updateDeviceName(reloaded, '   '),
          throwsArgumentError,
        );
      },
    );
  });
}
