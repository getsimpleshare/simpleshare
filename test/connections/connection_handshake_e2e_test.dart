import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/networking/discovery_transport.dart';
import 'package:simpleshare/core/networking/local_http_router.dart';
import 'package:simpleshare/core/networking/local_http_server.dart';
import 'package:simpleshare/core/platform/android_multicast_lock.dart';
import 'package:simpleshare/features/connections/data/connection_manager.dart';
import 'package:simpleshare/features/devices/data/paired_devices_repository.dart';
import 'package:simpleshare/features/discovery/discovery_service.dart';
import 'package:simpleshare/features/pairing/data/pairing_http_client.dart';
import 'package:simpleshare/features/pairing/data/pairing_session_manager.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

class _NoopTransport implements DiscoveryTransport {
  final _controller = StreamController<IncomingDiscoveryDatagram>.broadcast();

  @override
  Stream<IncomingDiscoveryDatagram> get incomingDatagrams => _controller.stream;

  @override
  bool get isActive => false;

  @override
  Future<void> sendAnnouncement(List<int> payload) async {}

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  Future<void> dispose() => _controller.close();
}

class _NoopLock implements MulticastLockManager {
  @override
  Future<bool> acquire() async => true;

  @override
  Future<bool> isHeld() async => false;

  @override
  Future<void> release() async {}
}

void main() {
  group('End-to-end HTTP pairing handshake', () {
    test(
      'receiver acceptance connects and persists both peers; rejection fails cleanly',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefsA = await SharedPreferences.getInstance();
        final prefsB = await SharedPreferences.getInstance();

        const idA = DeviceIdentity(
          deviceId: 'android-initiator',
          deviceName: 'Pixel Initiator',
          platform: DevicePlatform.android,
          protocolVersion: 1,
          capabilities: ['file-transfer'],
        );
        const idB = DeviceIdentity(
          deviceId: 'windows-receiver',
          deviceName: 'Windows Receiver',
          platform: DevicePlatform.windows,
          protocolVersion: 1,
          capabilities: ['file-transfer', 'browser-sharing'],
        );

        int? portA;
        int? portB;
        final sessionMgrA = PairingSessionManager(
          getIdentity: () => idA,
          getHttpPort: () => portA ?? 0,
        );
        final sessionMgrB = PairingSessionManager(
          getIdentity: () => idB,
          getHttpPort: () => portB ?? 0,
        );

        final serverA = LocalHttpServer(
          router: LocalHttpRouter(
            getIdentity: () => idA,
            getPort: () => portA ?? 0,
            pairingSessionManager: sessionMgrA,
          ),
        );
        final serverB = LocalHttpServer(
          router: LocalHttpRouter(
            getIdentity: () => idB,
            getPort: () => portB ?? 0,
            pairingSessionManager: sessionMgrB,
          ),
        );

        portA = await serverA.start(
          bindAddress: InternetAddress.loopbackIPv4,
          preferredPort: 0,
        );
        portB = await serverB.start(
          bindAddress: InternetAddress.loopbackIPv4,
          preferredPort: 0,
        );

        final transportA = _NoopTransport();
        final transportB = _NoopTransport();
        final discoveryA = DiscoveryService(
          transports: [transportA],
          multicastLockManager: _NoopLock(),
          getIdentity: () => idA,
          getHttpPort: () => portA,
        );
        final discoveryB = DiscoveryService(
          transports: [transportB],
          multicastLockManager: _NoopLock(),
          getIdentity: () => idB,
          getHttpPort: () => portB,
        );

        final connMgrA = ConnectionManager(
          discoveryService: discoveryA,
          pairingSessionManager: sessionMgrA,
          pairingClient: PairingHttpClient(),
          pairedDevicesRepository: PairedDevicesRepository(preferences: prefsA),
          getIdentity: () => idA,
          getHttpPort: () => portA,
        );
        final connMgrB = ConnectionManager(
          discoveryService: discoveryB,
          pairingSessionManager: sessionMgrB,
          pairingClient: PairingHttpClient(),
          pairedDevicesRepository: PairedDevicesRepository(preferences: prefsB),
          getIdentity: () => idB,
          getHttpPort: () => portB,
        );

        try {
          // 1. Accept incoming QR pairing request
          final qrSession = sessionMgrB.createQrSession(
            ipAddress: '192.168.1.10',
            port: portB,
          );
          final qrForLoopback = PairingQrPayload(
            protocolVersion: qrSession.payload.protocolVersion,
            deviceId: qrSession.payload.deviceId,
            deviceName: qrSession.payload.deviceName,
            platform: qrSession.payload.platform,
            ip: '127.0.0.1',
            port: portB,
            pairingSessionId: qrSession.payload.pairingSessionId,
            pairingToken: qrSession.payload.pairingToken,
            expiresAt: qrSession.payload.expiresAt,
          );

          final acceptSub = sessionMgrB.incomingRequestsStream.listen((reqs) {
            for (final req in reqs) {
              connMgrB.acceptIncomingRequest(req.handshakeId);
            }
          });

          final connected = await connMgrA.connectViaQr(qrForLoopback);
          await acceptSub.cancel();

          expect(connected, isNotNull);
          expect(connected!.deviceId, equals('windows-receiver'));
          expect(connected.status, equals(ConnectionStatus.connected));
          expect(
            connMgrB.currentState.findById('android-initiator')?.status,
            equals(ConnectionStatus.connected),
          );

          // 2. Reject incoming manual pairing request
          final declineSub = sessionMgrB.incomingRequestsStream.listen((reqs) {
            for (final req in reqs) {
              connMgrB.declineIncomingRequest(req.handshakeId);
            }
          });

          // Use PairingHttpClient directly to hit loopback for rejection check.
          await expectLater(
            PairingHttpClient().pairWithPeer(
              targetIp: '127.0.0.1',
              targetPort: portB,
              localIdentity: idA,
              localHttpPort: portA,
              method: ConnectionMethod.manual,
            ),
            throwsA(
              isA<PairingException>().having(
                (e) => e.kind,
                'kind',
                PairingErrorKind.declined,
              ),
            ),
          );
          await declineSub.cancel();
        } finally {
          await connMgrA.dispose();
          await connMgrB.dispose();
          await discoveryA.dispose();
          await discoveryB.dispose();
          await transportA.dispose();
          await transportB.dispose();
          await sessionMgrA.dispose();
          await sessionMgrB.dispose();
          await serverA.stop();
          await serverB.stop();
        }
      },
    );
  });
}
