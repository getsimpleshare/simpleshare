import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simpleshare/features/browser_sharing/data/browser_security_guard.dart';
import 'package:simpleshare/features/browser_sharing/data/browser_session_manager.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

void main() {
  group('BrowserSessionManager', () {
    const hostIdentity = DeviceIdentity(
      deviceId: 'host-1',
      deviceName: 'Windows Host',
      platform: DevicePlatform.windows,
      protocolVersion: 1,
      capabilities: ['browser-sharing'],
    );

    test(
      'issues tokens, prevents bootstrap replay, allows clientToken refresh, and enforces client limit',
      () async {
        var now = DateTime.utc(2026, 12, 3, 2, 0, 0);
        final manager = BrowserSessionManager(
          getIdentity: () => hostIdentity,
          now: () => now,
          sessionTtl: const Duration(minutes: 10),
          maxClients: 2,
        );

        final session = await manager.startSession(
          ipAddress: '192.168.1.10',
          port: 45821,
        );
        expect(session.bootstrapToken.length, greaterThanOrEqualTo(32));
        expect(session.accessCode.length, equals(6));
        expect(
          session.qrShareUrl,
          equals('http://192.168.1.10:45821/?token=${session.bootstrapToken}'),
        );

        // Connect client 1 with QR bootstrapToken
        final c1 = manager.connectClient(
          body: {'bootstrapToken': session.bootstrapToken},
          remoteIp: '192.168.1.25',
          userAgent: 'Mozilla/5.0 (Linux; Android 14) Chrome/120.0.0.0',
        );
        expect(c1.statusCode, equals(HttpStatus.ok));
        expect(c1.body['clientName'], equals('Chrome on Android'));
        final c1Token = c1.body['clientToken'] as String;

        // Replaying same QR bootstrapToken fails
        final replay = manager.connectClient(
          body: {'bootstrapToken': session.bootstrapToken},
          remoteIp: '192.168.1.30',
        );
        expect(replay.statusCode, equals(HttpStatus.conflict));
        expect(replay.body['errorCode'], equals('BOOTSTRAP_TOKEN_USED'));

        // Page refresh using clientToken succeeds
        final refresh = manager.connectClient(
          body: {'clientToken': c1Token},
          remoteIp: '192.168.1.25',
        );
        expect(refresh.statusCode, equals(HttpStatus.ok));
        expect(refresh.body['clientId'], equals(c1.body['clientId']));

        // Connect client 2 using 6-digit accessCode
        final c2 = manager.connectClient(
          body: {'accessCode': session.accessCode},
          remoteIp: '192.168.1.26',
          userAgent: 'Mozilla/5.0 (Windows NT 10.0) Edg/120.0',
        );
        expect(c2.statusCode, equals(HttpStatus.ok));
        expect(c2.body['clientName'], equals('Edge on Windows'));

        // Client 3 blocked by maxClients = 2
        final c3 = manager.connectClient(
          body: {'accessCode': session.accessCode},
          remoteIp: '192.168.1.27',
        );
        expect(c3.statusCode, equals(HttpStatus.tooManyRequests));

        // Expiration enforced
        now = now.add(const Duration(minutes: 11));
        final expired = manager.connectClient(
          body: {'clientToken': c1Token},
          remoteIp: '192.168.1.25',
        );
        expect(expired.statusCode, equals(HttpStatus.gone));

        await manager.dispose();
      },
    );

    test('revokes session and rejects wrong access codes', () async {
      final manager = BrowserSessionManager(getIdentity: () => hostIdentity);
      await manager.startSession(ipAddress: '192.168.1.10', port: 45821);

      final wrongCode = manager.connectClient(
        body: {'accessCode': '000000'},
        remoteIp: '192.168.1.40',
      );
      expect(wrongCode.statusCode, equals(HttpStatus.unauthorized));

      await manager.stopSession();
      final afterStop = manager.connectClient(
        body: {'accessCode': '000000'},
        remoteIp: '192.168.1.40',
      );
      expect(afterStop.statusCode, equals(HttpStatus.forbidden));
      await manager.dispose();
    });
  });

  group('BrowserSecurityGuard', () {
    test('derives browser client labels accurately', () {
      expect(
        BrowserSecurityGuard.deriveClientLabel(
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/130.0.0.0 Edg/130.0.0.0',
        ),
        equals('Edge on Windows'),
      );
      expect(
        BrowserSecurityGuard.deriveClientLabel(
          'Mozilla/5.0 (Linux; Android 14) Chrome/130.0.0.0 Mobile',
        ),
        equals('Chrome on Android'),
      );
    });
  });
}
