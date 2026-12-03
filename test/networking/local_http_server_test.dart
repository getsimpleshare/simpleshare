import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/networking/local_http_router.dart';
import 'package:simpleshare/core/networking/local_http_server.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

void main() {
  group('LocalHttpServer & LocalHttpRouter', () {
    const testIdentity = DeviceIdentity(
      deviceId: 'test-device-id',
      deviceName: 'Test Windows Node',
      platform: DevicePlatform.windows,
      protocolVersion: 1,
      capabilities: ['file-transfer', 'folder-transfer', 'browser-sharing'],
    );

    late LocalHttpServer server;
    int? boundPort;

    setUp(() async {
      final router = LocalHttpRouter(
        getIdentity: () => testIdentity,
        getPort: () => boundPort ?? 0,
        now: () => DateTime.utc(2026, 12, 3, 1, 0, 0),
      );
      server = LocalHttpServer(router: router);
      boundPort = await server.start(
        bindAddress: InternetAddress.loopbackIPv4,
        preferredPort: 0,
      );
    });

    tearDown(() async {
      await server.stop();
    });

    test('GET /api/v1/health returns 200 OK with server status', () async {
      final client = HttpClient();
      try {
        final request = await client.getUrl(
          Uri.parse(
            'http://127.0.0.1:$boundPort${NetworkConstants.healthEndpoint}',
          ),
        );
        final response = await request.close();
        final body = await utf8.decodeStream(response);
        final json = jsonDecode(body) as Map<String, dynamic>;

        expect(response.statusCode, equals(HttpStatus.ok));
        expect(json['status'], equals('ok'));
        expect(json['service'], equals('simpleshare'));
        expect(json['protocolVersion'], equals(1));
        expect(json['httpPort'], equals(boundPort));
        expect(json['timestamp'], equals('2026-12-03T01:00:00.000Z'));
      } finally {
        client.close();
      }
    });

    test(
      'GET /api/v1/device returns public device discovery metadata',
      () async {
        final client = HttpClient();
        try {
          final request = await client.getUrl(
            Uri.parse(
              'http://127.0.0.1:$boundPort${NetworkConstants.deviceEndpoint}',
            ),
          );
          final response = await request.close();
          final body = await utf8.decodeStream(response);
          final json = jsonDecode(body) as Map<String, dynamic>;

          expect(response.statusCode, equals(HttpStatus.ok));
          expect(json['deviceId'], equals('test-device-id'));
          expect(json['deviceName'], equals('Test Windows Node'));
          expect(json['platform'], equals('windows'));
          expect(json['protocolVersion'], equals(1));
          expect(json['httpPort'], equals(boundPort));
          expect(
            json['capabilities'],
            equals(['file-transfer', 'folder-transfer', 'browser-sharing']),
          );
        } finally {
          client.close();
        }
      },
    );

    test(
      'returns 405 for unsupported method and 404 for unknown routes',
      () async {
        final client = HttpClient();
        try {
          final postReq = await client.postUrl(
            Uri.parse(
              'http://127.0.0.1:$boundPort${NetworkConstants.healthEndpoint}',
            ),
          );
          final postResp = await postReq.close();
          await postResp.drain<void>();
          expect(postResp.statusCode, equals(HttpStatus.methodNotAllowed));

          final missingReq = await client.getUrl(
            Uri.parse('http://127.0.0.1:$boundPort/api/v1/unknown'),
          );
          final missingResp = await missingReq.close();
          await missingResp.drain<void>();
          expect(missingResp.statusCode, equals(HttpStatus.notFound));
        } finally {
          client.close();
        }
      },
    );

    test('falls back to ephemeral port when preferredPort is busy', () async {
      final secondRouter = LocalHttpRouter(
        getIdentity: () => testIdentity,
        getPort: () => 0,
      );
      final secondServer = LocalHttpServer(router: secondRouter);
      try {
        final secondPort = await secondServer.start(
          bindAddress: InternetAddress.loopbackIPv4,
          preferredPort: boundPort!,
        );
        expect(secondPort, isPositive);
        expect(secondPort, isNot(equals(boundPort)));
      } finally {
        await secondServer.stop();
      }
    });
  });
}
