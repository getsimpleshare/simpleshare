import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:simpleshare/core/security/local_network_policy.dart';

void main() {
  group('LocalNetworkPolicy', () {
    test(
      'identifies usable local IPv4 addresses and rejects loopback/link-local',
      () {
        expect(
          LocalNetworkPolicy.isUsableIpv4(InternetAddress('192.168.1.25')),
          isTrue,
        );
        expect(
          LocalNetworkPolicy.isUsableIpv4(InternetAddress('10.0.0.5')),
          isTrue,
        );
        expect(
          LocalNetworkPolicy.isUsableIpv4(InternetAddress('127.0.0.1')),
          isFalse,
        );
        expect(
          LocalNetworkPolicy.isUsableIpv4(InternetAddress('169.254.10.20')),
          isFalse,
        );
        expect(
          LocalNetworkPolicy.isUsableIpv4(InternetAddress('0.0.0.0')),
          isFalse,
        );
        expect(
          LocalNetworkPolicy.isUsableIpv4(InternetAddress('::1')),
          isFalse,
        );
      },
    );

    test('identifies RFC 1918 and CGNAT private IPv4 subnets', () {
      expect(
        LocalNetworkPolicy.isPrivateIpv4(InternetAddress('192.168.137.1')),
        isTrue,
      );
      expect(
        LocalNetworkPolicy.isPrivateIpv4(InternetAddress('10.12.0.4')),
        isTrue,
      );
      expect(
        LocalNetworkPolicy.isPrivateIpv4(InternetAddress('172.16.0.1')),
        isTrue,
      );
      expect(
        LocalNetworkPolicy.isPrivateIpv4(InternetAddress('172.31.255.254')),
        isTrue,
      );
      expect(
        LocalNetworkPolicy.isPrivateIpv4(InternetAddress('100.64.0.1')),
        isTrue,
      );
      expect(
        LocalNetworkPolicy.isPrivateIpv4(InternetAddress('172.32.0.1')),
        isFalse,
      );
      expect(
        LocalNetworkPolicy.isPrivateIpv4(InternetAddress('8.8.8.8')),
        isFalse,
      );
    });
  });
}
