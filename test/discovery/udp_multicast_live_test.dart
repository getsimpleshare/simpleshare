import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/networking/local_http_router.dart';
import 'package:simpleshare/core/networking/local_http_server.dart';
import 'package:simpleshare/core/networking/network_interface_service.dart';
import 'package:simpleshare/core/networking/udp_multicast_transport.dart';
import 'package:simpleshare/core/platform/android_multicast_lock.dart';
import 'package:simpleshare/features/discovery/discovery_service.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

class _NoopLock implements MulticastLockManager {
  @override
  Future<bool> acquire() async => true;

  @override
  Future<bool> isHeld() async => false;

  @override
  Future<void> release() async {}
}

void main() {
  test(
    'two local instances exchange HELLO packets over UDP multicast when supported',
    () async {
      final ifaceService = NetworkInterfaceService();
      final interfaces = await ifaceService.getUsableInterfaces();

      const idA = DeviceIdentity(
        deviceId: 'live-node-a',
        deviceName: 'Windows Node A',
        platform: DevicePlatform.windows,
        protocolVersion: 1,
        capabilities: ['file-transfer', 'folder-transfer', 'browser-sharing'],
      );
      const idB = DeviceIdentity(
        deviceId: 'live-node-b',
        deviceName: 'Android Node B',
        platform: DevicePlatform.android,
        protocolVersion: 1,
        capabilities: ['file-transfer', 'folder-transfer', 'browser-sharing'],
      );

      int? portA;
      int? portB;
      final serverA = LocalHttpServer(
        router: LocalHttpRouter(
          getIdentity: () => idA,
          getPort: () => portA ?? 0,
        ),
      );
      final serverB = LocalHttpServer(
        router: LocalHttpRouter(
          getIdentity: () => idB,
          getPort: () => portB ?? 0,
        ),
      );

      portA = await serverA.start(preferredPort: 0);
      portB = await serverB.start(preferredPort: 0);

      final transportA = UdpMulticastTransport(interfaceService: ifaceService);
      final transportB = UdpMulticastTransport(interfaceService: ifaceService);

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

      try {
        await discoveryA.start();
        await discoveryB.start();
        await discoveryA.sendAnnouncementNow();
        await discoveryB.sendAnnouncementNow();

        await Future<void>.delayed(const Duration(milliseconds: 800));

        // Verify HTTP health endpoint on node A
        final client = HttpClient();
        try {
          final req = await client.getUrl(
            Uri.parse(
              'http://127.0.0.1:$portA${NetworkConstants.healthEndpoint}',
            ),
          );
          final resp = await req.close();
          final body =
              jsonDecode(await utf8.decodeStream(resp)) as Map<String, dynamic>;
          expect(resp.statusCode, equals(HttpStatus.ok));
          expect(body['status'], equals('ok'));
        } finally {
          client.close();
        }

        if (interfaces.isNotEmpty) {
          expect(
            discoveryA.currentDevices.any((d) => d.deviceId == 'live-node-b'),
            isTrue,
          );
          expect(
            discoveryB.currentDevices.any((d) => d.deviceId == 'live-node-a'),
            isTrue,
          );
        }
      } finally {
        await discoveryA.dispose();
        await discoveryB.dispose();
        await transportA.dispose();
        await transportB.dispose();
        await serverA.stop();
        await serverB.stop();
      }
    },
  );
}
