import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/networking/discovery_transport.dart';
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

class _SlowFakePairingClient extends PairingHttpClient {
  int callCount = 0;

  @override
  Future<PairedPeerDetails> pairWithPeer({
    required String targetIp,
    required int targetPort,
    required DeviceIdentity localIdentity,
    required int localHttpPort,
    required ConnectionMethod method,
    String? pairingSessionId,
    String? pairingToken,
    void Function(ConnectionStatus status)? onStageChanged,
    bool Function()? isCancelled,
  }) async {
    callCount++;
    onStageChanged?.call(ConnectionStatus.connecting);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    onStageChanged?.call(ConnectionStatus.awaitingApproval);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return PairedPeerDetails(
      deviceId: 'peer-remote-1',
      deviceName: 'Remote Phone',
      platform: DevicePlatform.android,
      ipAddress: targetIp,
      httpPort: targetPort,
      capabilities: const ['file-transfer'],
    );
  }

  @override
  Future<void> notifyDisconnect({
    required String targetIp,
    required int targetPort,
    required String localDeviceId,
  }) async {}
}

void main() {
  group('ConnectionManager', () {
    const localIdentity = DeviceIdentity(
      deviceId: 'local-win-1',
      deviceName: 'Local Windows',
      platform: DevicePlatform.windows,
      protocolVersion: 1,
      capabilities: ['file-transfer'],
    );

    test('validates IP and port before manual connection', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final transport = _NoopTransport();
      final discovery = DiscoveryService(
        transports: [transport],
        multicastLockManager: _NoopLock(),
        getIdentity: () => localIdentity,
        getHttpPort: () => 45821,
      );
      final sessionManager = PairingSessionManager(
        getIdentity: () => localIdentity,
        getHttpPort: () => 45821,
      );
      final client = _SlowFakePairingClient();

      final manager = ConnectionManager(
        discoveryService: discovery,
        pairingSessionManager: sessionManager,
        pairingClient: client,
        pairedDevicesRepository: PairedDevicesRepository(preferences: prefs),
        getIdentity: () => localIdentity,
        getHttpPort: () => 45821,
      );

      await manager.connectManually(ipAddress: '127.0.0.1', port: 45821);
      expect(
        manager.currentState.activeAttempt?.status,
        equals(ConnectionStatus.failed),
      );
      expect(client.callCount, equals(0));

      await manager.connectManually(ipAddress: 'not-an-ip', port: 45821);
      expect(
        manager.currentState.activeAttempt?.status,
        equals(ConnectionStatus.failed),
      );
      expect(client.callCount, equals(0));

      await manager.connectManually(ipAddress: '192.168.1.50', port: 70000);
      expect(
        manager.currentState.activeAttempt?.status,
        equals(ConnectionStatus.failed),
      );
      expect(client.callCount, equals(0));

      await manager.dispose();
      await sessionManager.dispose();
      await discovery.dispose();
      await transport.dispose();
    });

    test(
      'guards simultaneous attempts and transitions through connecting -> awaitingApproval -> connected -> disconnected -> forgotten',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final transport = _NoopTransport();
        final discovery = DiscoveryService(
          transports: [transport],
          multicastLockManager: _NoopLock(),
          getIdentity: () => localIdentity,
          getHttpPort: () => 45821,
        );
        final sessionManager = PairingSessionManager(
          getIdentity: () => localIdentity,
          getHttpPort: () => 45821,
        );
        final client = _SlowFakePairingClient();

        final manager = ConnectionManager(
          discoveryService: discovery,
          pairingSessionManager: sessionManager,
          pairingClient: client,
          pairedDevicesRepository: PairedDevicesRepository(preferences: prefs),
          getIdentity: () => localIdentity,
          getHttpPort: () => 45821,
        );

        final statuses = <ConnectionStatus?>[];
        final sub = manager.stateStream.listen((state) {
          statuses.add(state.activeAttempt?.status);
        });

        final future1 = manager.connectManually(
          ipAddress: '192.168.1.44',
          port: 45821,
        );
        final future2 = manager.connectManually(
          ipAddress: '192.168.1.44',
          port: 45821,
        );
        await Future.wait([future1, future2]);
        await pumpEventQueue();

        expect(client.callCount, equals(1));
        expect(
          statuses,
          containsAllInOrder([
            ConnectionStatus.connecting,
            ConnectionStatus.awaitingApproval,
            ConnectionStatus.connected,
          ]),
        );

        final peer = manager.currentState.findById('peer-remote-1');
        expect(peer, isNotNull);
        expect(peer!.status, equals(ConnectionStatus.connected));
        expect(peer.isPaired, isTrue);

        await manager.disconnectDevice('peer-remote-1');
        expect(
          manager.currentState.findById('peer-remote-1')?.status,
          equals(ConnectionStatus.disconnected),
        );

        await manager.forgetDevice('peer-remote-1');
        expect(manager.currentState.findById('peer-remote-1'), isNull);
        expect(manager.currentState.pairedDevices, isEmpty);

        await sub.cancel();
        await manager.dispose();
        await sessionManager.dispose();
        await discovery.dispose();
        await transport.dispose();
      },
    );
  });
}
