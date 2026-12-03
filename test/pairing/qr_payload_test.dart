import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

void main() {
  group('PairingQrPayload', () {
    final now = DateTime.utc(2026, 12, 3, 1, 0, 0);

    test('encodes and decodes a valid QR pairing payload', () {
      final payload = PairingQrPayload(
        protocolVersion: 1,
        deviceId: 'win-device-1',
        deviceName: 'Office PC',
        platform: DevicePlatform.windows,
        ip: '192.168.1.10',
        port: 45821,
        pairingSessionId: 'session-abc',
        pairingToken: 'secure-token-xyz',
        expiresAt: now.add(const Duration(minutes: 3)).millisecondsSinceEpoch,
      );

      final encoded = payload.toJsonString();
      final result = PairingQrPayload.parse(
        encoded,
        now: now,
        selfDeviceId: 'android-device-2',
      );

      expect(result.isValid, isTrue);
      expect(result.payload!.deviceId, equals('win-device-1'));
      expect(result.payload!.deviceName, equals('Office PC'));
      expect(result.payload!.platform, equals(DevicePlatform.windows));
      expect(result.payload!.ip, equals('192.168.1.10'));
      expect(result.payload!.port, equals(45821));
      expect(result.payload!.pairingSessionId, equals('session-abc'));
      expect(result.payload!.pairingToken, equals('secure-token-xyz'));
    });

    test(
      'rejects malformed, unsupported version, invalid IP/port, expired, and self QR payloads',
      () {
        expect(
          PairingQrPayload.parse('https://example.com', now: now).error,
          equals(QrValidationError.malformed),
        );
        expect(
          PairingQrPayload.parse('', now: now).error,
          equals(QrValidationError.malformed),
        );

        final validMap = <String, dynamic>{
          'protocolVersion': 1,
          'deviceId': 'peer-1',
          'deviceName': 'Pixel',
          'platform': 'android',
          'ip': '192.168.1.20',
          'port': 45821,
          'pairingSessionId': 'sess-1',
          'pairingToken': 'tok-1',
          'expiresAt': now
              .add(const Duration(minutes: 2))
              .millisecondsSinceEpoch,
        };

        expect(
          PairingQrPayload.parse(
            jsonEncode({...validMap, 'protocolVersion': 99}),
            now: now,
          ).error,
          equals(QrValidationError.unsupportedVersion),
        );

        expect(
          PairingQrPayload.parse(
            jsonEncode({...validMap, 'ip': '127.0.0.1'}),
            now: now,
          ).error,
          equals(QrValidationError.invalidAddress),
        );

        expect(
          PairingQrPayload.parse(
            jsonEncode({...validMap, 'ip': '169.254.1.10'}),
            now: now,
          ).error,
          equals(QrValidationError.invalidAddress),
        );

        expect(
          PairingQrPayload.parse(
            jsonEncode({...validMap, 'port': 70000}),
            now: now,
          ).error,
          equals(QrValidationError.invalidAddress),
        );

        expect(
          PairingQrPayload.parse(
            jsonEncode({
              ...validMap,
              'expiresAt': now
                  .subtract(const Duration(seconds: 1))
                  .millisecondsSinceEpoch,
            }),
            now: now,
          ).error,
          equals(QrValidationError.expired),
        );

        expect(
          PairingQrPayload.parse(
            jsonEncode(validMap),
            now: now,
            selfDeviceId: 'peer-1',
          ).error,
          equals(QrValidationError.selfDevice),
        );
      },
    );
  });
}
