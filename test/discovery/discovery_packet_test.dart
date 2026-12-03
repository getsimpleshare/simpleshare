import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:simpleshare/core/networking/discovery_packet.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

void main() {
  group('DiscoveryPacket', () {
    test('serializes and parses a valid HELLO packet', () {
      const identity = DeviceIdentity(
        deviceId: 'dev-123',
        deviceName: 'My Windows PC',
        platform: DevicePlatform.windows,
        protocolVersion: 1,
        capabilities: ['file-transfer', 'folder-transfer', 'browser-sharing'],
      );

      final packet = DiscoveryPacket.helloFromIdentity(
        identity: identity,
        httpPort: 45821,
      );
      final bytes = packet.toBytes();
      final parsed = DiscoveryPacket.tryParse(bytes);

      expect(parsed, isNotNull);
      expect(parsed!.type, equals('HELLO'));
      expect(parsed.protocolVersion, equals(1));
      expect(parsed.deviceId, equals('dev-123'));
      expect(parsed.deviceName, equals('My Windows PC'));
      expect(parsed.platform, equals(DevicePlatform.windows));
      expect(parsed.httpPort, equals(45821));
      expect(
        parsed.capabilities,
        equals(['file-transfer', 'folder-transfer', 'browser-sharing']),
      );
    });

    test('returns null for malformed JSON or non-UTF8 bytes', () {
      expect(DiscoveryPacket.tryParse(const []), isNull);
      expect(DiscoveryPacket.tryParse(const [0xFF, 0xFE, 0xFD]), isNull);
      expect(DiscoveryPacket.tryParse(utf8.encode('not json')), isNull);
      expect(DiscoveryPacket.tryParse(utf8.encode('[1, 2, 3]')), isNull);
    });

    test('rejects packets with invalid type, port, or missing fields', () {
      final base = <String, dynamic>{
        'type': 'HELLO',
        'protocolVersion': 1,
        'deviceId': 'peer-1',
        'deviceName': 'Pixel 9',
        'platform': 'android',
        'httpPort': 45821,
        'capabilities': ['file-transfer'],
      };

      expect(
        DiscoveryPacket.tryParse(
          utf8.encode(jsonEncode({...base, 'type': 'PING'})),
        ),
        isNull,
      );
      expect(
        DiscoveryPacket.tryParse(
          utf8.encode(jsonEncode({...base, 'protocolVersion': 0})),
        ),
        isNull,
      );
      expect(
        DiscoveryPacket.tryParse(
          utf8.encode(jsonEncode({...base, 'deviceId': '  '})),
        ),
        isNull,
      );
      expect(
        DiscoveryPacket.tryParse(
          utf8.encode(jsonEncode({...base, 'deviceName': ''})),
        ),
        isNull,
      );
      expect(
        DiscoveryPacket.tryParse(
          utf8.encode(jsonEncode({...base, 'httpPort': 70000})),
        ),
        isNull,
      );
      expect(
        DiscoveryPacket.tryParse(
          utf8.encode(
            jsonEncode({
              ...base,
              'capabilities': [123],
            }),
          ),
        ),
        isNull,
      );
    });
  });
}
