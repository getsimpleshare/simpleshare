import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simpleshare/features/pairing/data/pairing_session_manager.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

void main() {
  group('PairingSessionManager', () {
    const hostIdentity = DeviceIdentity(
      deviceId: 'host-win-1',
      deviceName: 'Windows Host',
      platform: DevicePlatform.windows,
      protocolVersion: 1,
      capabilities: ['file-transfer'],
    );

    test('enforces single-use and expiration for QR pairing tokens', () async {
      var clock = DateTime.utc(2026, 12, 3, 1, 0, 0);
      final manager = PairingSessionManager(
        getIdentity: () => hostIdentity,
        getHttpPort: () => 45821,
        now: () => clock,
      );

      final qrSession = manager.createQrSession(
        ipAddress: '192.168.1.10',
        port: 45821,
        ttl: const Duration(minutes: 2),
      );

      // Wrong token fails.
      final wrongToken = manager.initiateInboundPairing(
        remoteAddress: InternetAddress('192.168.1.22'),
        body: {
          'protocolVersion': 1,
          'deviceId': 'peer-android-1',
          'deviceName': 'Pixel 9',
          'platform': 'android',
          'httpPort': 45821,
          'connectionMethod': 'qr',
          'pairingSessionId': qrSession.payload.pairingSessionId,
          'pairingToken': 'wrong-token',
        },
      );
      expect(wrongToken.statusCode, equals(HttpStatus.unauthorized));

      // First valid use succeeds and consumes the QR token.
      final firstUse = manager.initiateInboundPairing(
        remoteAddress: InternetAddress('192.168.1.22'),
        body: {
          'protocolVersion': 1,
          'deviceId': 'peer-android-1',
          'deviceName': 'Pixel 9',
          'platform': 'android',
          'httpPort': 45821,
          'connectionMethod': 'qr',
          'pairingSessionId': qrSession.payload.pairingSessionId,
          'pairingToken': qrSession.payload.pairingToken,
        },
      );
      expect(firstUse.statusCode, equals(HttpStatus.accepted));

      // Replay with same QR token from another device is rejected.
      final replay = manager.initiateInboundPairing(
        remoteAddress: InternetAddress('192.168.1.30'),
        body: {
          'protocolVersion': 1,
          'deviceId': 'peer-android-2',
          'deviceName': 'Other Phone',
          'platform': 'android',
          'httpPort': 45821,
          'connectionMethod': 'qr',
          'pairingSessionId': qrSession.payload.pairingSessionId,
          'pairingToken': qrSession.payload.pairingToken,
        },
      );
      expect(replay.statusCode, equals(HttpStatus.conflict));
      expect(replay.body['errorCode'], equals('PAIRING_TOKEN_USED'));

      // Expired QR session is rejected.
      final expiringSession = manager.createQrSession(
        ipAddress: '192.168.1.10',
        port: 45821,
        ttl: const Duration(seconds: 30),
      );
      clock = clock.add(const Duration(seconds: 31));
      final expiredResult = manager.initiateInboundPairing(
        remoteAddress: InternetAddress('192.168.1.33'),
        body: {
          'protocolVersion': 1,
          'deviceId': 'peer-android-3',
          'deviceName': 'Late Phone',
          'platform': 'android',
          'httpPort': 45821,
          'connectionMethod': 'qr',
          'pairingSessionId': expiringSession.payload.pairingSessionId,
          'pairingToken': expiringSession.payload.pairingToken,
        },
      );
      expect(expiredResult.statusCode, equals(HttpStatus.gone));
      expect(expiredResult.body['errorCode'], equals('PAIRING_TOKEN_EXPIRED'));

      await manager.dispose();
    });

    test(
      'rejects simultaneous pairing attempts and approval token replay',
      () async {
        final manager = PairingSessionManager(
          getIdentity: () => hostIdentity,
          getHttpPort: () => 45821,
        );

        final first = manager.initiateInboundPairing(
          remoteAddress: InternetAddress('192.168.1.50'),
          body: {
            'protocolVersion': 1,
            'deviceId': 'peer-1',
            'deviceName': 'Peer One',
            'platform': 'android',
            'httpPort': 45821,
            'connectionMethod': 'discovery',
          },
        );
        expect(first.statusCode, equals(HttpStatus.accepted));
        final handshakeId = first.body['handshakeId'] as String;

        // Second concurrent request from the same device is rejected.
        final duplicate = manager.initiateInboundPairing(
          remoteAddress: InternetAddress('192.168.1.50'),
          body: {
            'protocolVersion': 1,
            'deviceId': 'peer-1',
            'deviceName': 'Peer One',
            'platform': 'android',
            'httpPort': 45821,
            'connectionMethod': 'discovery',
          },
        );
        expect(duplicate.statusCode, equals(HttpStatus.conflict));
        expect(
          duplicate.body['errorCode'],
          equals('PAIRING_ALREADY_IN_PROGRESS'),
        );

        // Accept and retrieve approvalToken.
        manager.acceptRequest(handshakeId);
        final confirm = await manager.awaitOrCheckConfirmation(
          body: {'handshakeId': handshakeId, 'deviceId': 'peer-1'},
        );
        expect(confirm.statusCode, equals(HttpStatus.ok));
        final approvalToken = confirm.body['approvalToken'] as String;

        // Complete succeeds once.
        final complete = await manager.completeInboundPairing(
          body: {
            'handshakeId': handshakeId,
            'deviceId': 'peer-1',
            'approvalToken': approvalToken,
          },
        );
        expect(complete.statusCode, equals(HttpStatus.ok));

        // Replaying complete with the same approvalToken fails.
        final replayComplete = await manager.completeInboundPairing(
          body: {
            'handshakeId': handshakeId,
            'deviceId': 'peer-1',
            'approvalToken': approvalToken,
          },
        );
        expect(replayComplete.statusCode, equals(HttpStatus.conflict));
        expect(
          replayComplete.body['errorCode'],
          equals('APPROVAL_TOKEN_REPLAYED'),
        );

        await manager.dispose();
      },
    );
  });
}
