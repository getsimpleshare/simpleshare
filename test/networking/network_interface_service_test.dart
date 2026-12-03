import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simpleshare/core/networking/network_interface_service.dart';
import 'package:simpleshare/shared/models/network_interface_info.dart';

void main() {
  group('NetworkInterfaceService', () {
    test('classifies Wi-Fi, hotspot/USB, Ethernet, and virtual adapters', () {
      expect(
        NetworkInterfaceService.classifyInterface('Wi-Fi'),
        equals(NetworkConnectionKind.wifi),
      );
      expect(
        NetworkInterfaceService.classifyInterface('wlan0'),
        equals(NetworkConnectionKind.wifi),
      );
      expect(
        NetworkInterfaceService.classifyInterface('rndis0'),
        equals(NetworkConnectionKind.hotspotOrUsb),
      );
      expect(
        NetworkInterfaceService.classifyInterface('Local Area Connection* 10'),
        equals(NetworkConnectionKind.hotspotOrUsb),
      );
      expect(
        NetworkInterfaceService.classifyInterface('Ethernet'),
        equals(NetworkConnectionKind.ethernet),
      );
      expect(
        NetworkInterfaceService.classifyInterface('vEthernet (WSL)'),
        equals(NetworkConnectionKind.virtualOrVpn),
      );
    });

    test(
      'returns empty list gracefully when listing interfaces throws SocketException',
      () async {
        final service = NetworkInterfaceService(
          interfaceLister: () async =>
              throw const SocketException('No network'),
        );

        final result = await service.getUsableInterfaces();
        expect(result, isEmpty);
      },
    );
  });
}
