import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simpleshare/core/networking/discovery_packet.dart';
import 'package:simpleshare/core/networking/discovery_transport.dart';
import 'package:simpleshare/core/platform/android_multicast_lock.dart';
import 'package:simpleshare/features/discovery/discovery_service.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';
import 'package:simpleshare/shared/models/discovered_device.dart';

class _FakeTransport implements DiscoveryTransport {
  final StreamController<IncomingDiscoveryDatagram> _controller =
      StreamController<IncomingDiscoveryDatagram>.broadcast();

  final List<List<int>> sentPayloads = <List<int>>[];
  bool _active = false;

  @override
  Stream<IncomingDiscoveryDatagram> get incomingDatagrams => _controller.stream;

  @override
  bool get isActive => _active;

  @override
  Future<void> start() async {
    _active = true;
  }

  @override
  Future<void> stop() async {
    _active = false;
  }

  @override
  Future<void> sendAnnouncement(List<int> payload) async {
    sentPayloads.add(payload);
  }

  void emitPacket(List<int> data, InternetAddress source) {
    _controller.add(
      IncomingDiscoveryDatagram(
        data: data,
        sourceAddress: source,
        source: DiscoverySource.multicast,
      ),
    );
  }

  Future<void> dispose() => _controller.close();
}

class _FakeMulticastLockManager implements MulticastLockManager {
  bool held = false;
  int acquireCalls = 0;
  int releaseCalls = 0;

  @override
  Future<bool> acquire() async {
    acquireCalls++;
    held = true;
    return true;
  }

  @override
  Future<void> release() async {
    releaseCalls++;
    held = false;
  }

  @override
  Future<bool> isHeld() async => held;
}

void main() {
  group('DiscoveryService', () {
    const localIdentity = DeviceIdentity(
      deviceId: 'local-device-id',
      deviceName: 'Local PC',
      platform: DevicePlatform.windows,
      protocolVersion: 1,
      capabilities: ['file-transfer'],
    );

    test(
      'acquires lock, announces HELLO, filters self, uses source IP, and prunes stale peers',
      () async {
        final transport = _FakeTransport();
        final lockManager = _FakeMulticastLockManager();
        var currentTime = DateTime.utc(2026, 12, 3, 1, 0, 0);

        final service = DiscoveryService(
          transports: [transport],
          multicastLockManager: lockManager,
          getIdentity: () => localIdentity,
          getHttpPort: () => 45821,
          now: () => currentTime,
          heartbeatInterval: const Duration(hours: 1),
          pruneInterval: const Duration(hours: 1),
        );

        final emittedLists = <List<DiscoveredDevice>>[];
        final sub = service.devicesStream.listen(emittedLists.add);

        await service.start();
        expect(lockManager.acquireCalls, equals(1));
        expect(lockManager.held, isTrue);
        expect(transport.sentPayloads, hasLength(1));

        // Self announcement should be ignored.
        final selfBytes = DiscoveryPacket.helloFromIdentity(
          identity: localIdentity,
          httpPort: 45821,
        ).toBytes();
        transport.emitPacket(selfBytes, InternetAddress('192.168.1.10'));

        // Malformed packet should be ignored safely.
        transport.emitPacket(
          utf8.encode('{bad'),
          InternetAddress('192.168.1.99'),
        );

        // Remote peer packet containing a spoofed IP field must use datagram source IP.
        final peerPayload = utf8.encode(
          jsonEncode(<String, dynamic>{
            'type': 'HELLO',
            'protocolVersion': 1,
            'deviceId': 'peer-android-1',
            'deviceName': 'Pixel Phone',
            'platform': 'android',
            'ip': '10.0.0.99',
            'httpPort': 46000,
            'capabilities': ['file-transfer', 'browser-sharing'],
          }),
        );
        transport.emitPacket(peerPayload, InternetAddress('192.168.1.42'));
        // Duplicate announcement from the same deviceId must not create a second entry.
        transport.emitPacket(peerPayload, InternetAddress('192.168.1.42'));
        // Duplicate announcement from the same deviceId must not create a second entry.
        transport.emitPacket(peerPayload, InternetAddress('192.168.1.42'));

        await pumpEventQueue();
        expect(service.currentDevices, hasLength(1));
        expect(service.currentDevices.first.deviceId, equals('peer-android-1'));
        expect(service.currentDevices.first.ipAddress, equals('192.168.1.42'));
        expect(service.currentDevices.first.httpPort, equals(46000));

        // Advance clock past 15s deviceTimeout and prune.
        currentTime = currentTime.add(const Duration(seconds: 16));
        service.pruneExpiredDevices();

        await pumpEventQueue();
        expect(service.currentDevices, isEmpty);
        expect(emittedLists.last, isEmpty);

        await service.stop();
        expect(lockManager.releaseCalls, equals(1));
        expect(lockManager.held, isFalse);

        await sub.cancel();
        await service.dispose();
        await transport.dispose();
      },
    );
  });
}
