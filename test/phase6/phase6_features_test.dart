import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/files/file_destination.dart';
import 'package:simpleshare/core/interop/localsend_compat_poc.dart';
import 'package:simpleshare/core/networking/discovery_transport.dart';
import 'package:simpleshare/core/networking/local_http_router.dart';
import 'package:simpleshare/core/networking/local_http_server.dart';
import 'package:simpleshare/core/platform/android_multicast_lock.dart';
import 'package:simpleshare/features/connections/data/connection_manager.dart';
import 'package:simpleshare/features/devices/data/paired_devices_repository.dart';
import 'package:simpleshare/features/devices/domain/paired_device.dart';
import 'package:simpleshare/features/discovery/discovery_service.dart';
import 'package:simpleshare/features/pairing/data/pairing_http_client.dart';
import 'package:simpleshare/features/pairing/data/pairing_session_manager.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/features/text_sharing/data/text_share_manager.dart';
import 'package:simpleshare/features/text_sharing/domain/text_share_models.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';
import 'package:simpleshare/shared/models/discovered_device.dart';

class _NoopLock implements MulticastLockManager {
  @override
  Future<bool> acquire() async => true;
  @override
  Future<bool> isHeld() async => false;
  @override
  Future<void> release() async {}
}

class _DummyTransport implements DiscoveryTransport {
  final _ctrl = StreamController<IncomingDiscoveryDatagram>.broadcast();
  @override
  Stream<IncomingDiscoveryDatagram> get incomingDatagrams => _ctrl.stream;
  @override
  bool get isActive => false;
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> sendAnnouncement(List<int> payload) async {}
  Future<void> dispose() => _ctrl.close();
}

void main() {
  setUpAll(() {
    // SharedPreferences mock calls ensureInitialized; keep real socket HTTP active.
    HttpOverrides.global = null;
  });

  test(
    'Two-way HTTP discovery registration discovers peers when UDP is inactive',
    () async {
      const idA = DeviceIdentity(
        deviceId: 'reg-peer-a',
        deviceName: 'Windows Host A',
        platform: DevicePlatform.windows,
        protocolVersion: 1,
        capabilities: <String>['file-transfer'],
      );
      const idB = DeviceIdentity(
        deviceId: 'reg-peer-b',
        deviceName: 'Android Peer B',
        platform: DevicePlatform.android,
        protocolVersion: 1,
        capabilities: <String>['file-transfer'],
      );

      final tA = _DummyTransport();
      final tB = _DummyTransport();
      int? portA;
      int? portB;

      final discA = DiscoveryService(
        transports: [tA],
        multicastLockManager: _NoopLock(),
        getIdentity: () => idA,
        getHttpPort: () => portA,
      );
      final discB = DiscoveryService(
        transports: [tB],
        multicastLockManager: _NoopLock(),
        getIdentity: () => idB,
        getHttpPort: () => portB,
      );

      final serverB = LocalHttpServer(
        router: LocalHttpRouter(
          getIdentity: () => idB,
          getPort: () => portB ?? 0,
          discoveryService: discB,
        ),
      );
      portA = 45901;
      portB = await serverB.start(
        bindAddress: InternetAddress.loopbackIPv4,
        preferredPort: 0,
      );

      try {
        final foundOnA = await discA.probePeerHttp(
          ip: '127.0.0.1',
          port: portB,
        );
        expect(foundOnA, isNotNull);
        expect(foundOnA!.deviceId, idB.deviceId);
        expect(foundOnA.source, DiscoverySource.httpRegister);
        expect(
          discB.currentDevices.any((d) => d.deviceId == idA.deviceId),
          isTrue,
        );
      } finally {
        await serverB.stop();
        await discA.dispose();
        await discB.dispose();
        await tA.dispose();
        await tB.dispose();
      }
    },
  );

  test(
    'Text & link sharing requires explicit consent, classifies links offline, and enforces 64KB cap',
    () async {
      expect(
        SafeTextShareInspector.tryExtractSafeUrlPreview(
          'https://localsend.org/docs',
        ),
        (scheme: 'https', displayHost: 'localsend.org'),
      );
      expect(
        SafeTextShareInspector.tryExtractSafeUrlPreview('javascript:alert(1)'),
        isNull,
      );

      const txId = DeviceIdentity(
        deviceId: 'text-tx',
        deviceName: 'Text Sender',
        platform: DevicePlatform.windows,
        protocolVersion: 1,
        capabilities: <String>['file-transfer'],
      );
      const rxId = DeviceIdentity(
        deviceId: 'text-rx',
        deviceName: 'Text Receiver',
        platform: DevicePlatform.android,
        protocolVersion: 1,
        capabilities: <String>['file-transfer'],
      );

      final txManager = TextShareManager(
        getIdentity: () => txId,
        isReceivingEnabled: () => true,
      );
      final rxManager = TextShareManager(
        getIdentity: () => rxId,
        isReceivingEnabled: () => true,
      );

      int? rxPort;
      final server = LocalHttpServer(
        router: LocalHttpRouter(
          getIdentity: () => rxId,
          getPort: () => rxPort ?? 0,
          textShareManager: rxManager,
        ),
      );
      rxPort = await server.start(
        bindAddress: InternetAddress.loopbackIPv4,
        preferredPort: 0,
      );

      try {
        // Oversize guard
        await expectLater(
          () => txManager.sendTextOffer(
            peerDeviceName: rxId.deviceName,
            peerPlatform: rxId.platform,
            peerIp: '127.0.0.1',
            peerPort: rxPort!,
            content: 'a' * 20000,
          ),
          throwsArgumentError,
        );

        final offerSeen = Completer<IncomingTextShareOffer>();
        final sub = rxManager.stateStream.listen((st) {
          if (!offerSeen.isCompleted && st.pendingOffers.isNotEmpty) {
            offerSeen.complete(st.pendingOffers.first);
          }
        });

        final sendFuture = txManager.sendTextOffer(
          peerDeviceName: rxId.deviceName,
          peerPlatform: rxId.platform,
          peerIp: '127.0.0.1',
          peerPort: rxPort,
          content: 'https://example.com/share/123',
          fromClipboard: true,
        );

        final incoming = await offerSeen.future;
        expect(incoming.kind, TextShareKind.link);
        expect(incoming.fromClipboard, isTrue);
        expect(incoming.urlPreview?.displayHost, 'example.com');

        rxManager.acceptIncomingText(incoming.shareId);
        final record = await sendFuture;
        expect(record.status, TextShareStatus.accepted);
        await sub.cancel();
      } finally {
        await txManager.dispose();
        await rxManager.dispose();
        await server.stop();
      }
    },
  );

  test(
    'Favorites, aliases, recent sorting, and trusted device defaults work locally',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final repo = PairedDevicesRepository(preferences: prefs);
      final now = DateTime.utc(2026, 12, 3, 12, 0);

      await repo.saveDevice(
        PairedDevice(
          deviceId: 'd-1',
          deviceName: 'Phone A',
          platform: DevicePlatform.android,
          lastIpAddress: '192.168.1.20',
          lastHttpPort: 45821,
          capabilities: const <String>['file-transfer'],
          lastConnectedAt: now,
          connectionMethod: ConnectionMethod.qr,
        ),
      );
      await repo.saveDevice(
        PairedDevice(
          deviceId: 'd-2',
          deviceName: 'Laptop B',
          platform: DevicePlatform.windows,
          lastIpAddress: '192.168.1.21',
          lastHttpPort: 45821,
          capabilities: const <String>['file-transfer'],
          lastConnectedAt: now,
          connectionMethod: ConnectionMethod.manual,
        ),
      );

      final transport = _DummyTransport();
      final discovery = DiscoveryService(
        transports: [transport],
        multicastLockManager: _NoopLock(),
        getIdentity: () => const DeviceIdentity(
          deviceId: 'local-ctl',
          deviceName: 'Host',
          platform: DevicePlatform.windows,
          protocolVersion: 1,
          capabilities: <String>['file-transfer'],
        ),
        getHttpPort: () => 45821,
      );
      final pairingMgr = PairingSessionManager(
        getIdentity: () => const DeviceIdentity(
          deviceId: 'local-ctl',
          deviceName: 'Host',
          platform: DevicePlatform.windows,
          protocolVersion: 1,
          capabilities: <String>['file-transfer'],
        ),
        getHttpPort: () => 45821,
      );
      final connMgr = ConnectionManager(
        discoveryService: discovery,
        pairingSessionManager: pairingMgr,
        pairingClient: PairingHttpClient(),
        pairedDevicesRepository: repo,
        getIdentity: () => const DeviceIdentity(
          deviceId: 'local-ctl',
          deviceName: 'Host',
          platform: DevicePlatform.windows,
          protocolVersion: 1,
          capabilities: <String>['file-transfer'],
        ),
        getHttpPort: () => 45821,
      );

      try {
        // Safe defaults: confirmation required, fastAccept disabled.
        expect(
          connMgr.currentState.findById('d-1')!.requireConfirmation,
          isTrue,
        );
        expect(
          connMgr.currentState.findById('d-1')!.fastAcceptEnabled,
          isFalse,
        );

        await connMgr.toggleFavorite('d-2');
        await connMgr.setDeviceAlias('d-2', 'Work Laptop');
        await connMgr.markDeviceUsed('d-1');

        final peers = connMgr.currentState.peers;
        expect(peers.first.deviceId, 'd-2');
        expect(peers.first.isFavorite, isTrue);
        expect(peers.first.displayLabel, 'Work Laptop');
        expect(connMgr.currentState.recentPeers.length, 1);

        await connMgr.clearRecentHistory();
        expect(connMgr.currentState.recentPeers, isEmpty);

        await connMgr.forgetDevice('d-2');
        expect(connMgr.currentState.findById('d-2'), isNull);
      } finally {
        await connMgr.dispose();
        await discovery.dispose();
        await pairingMgr.dispose();
        await transport.dispose();
      }
    },
  );

  test(
    'FileConflictPolicy handles skip, rename, and explicit replace accurately',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'simpleshare_conflict_',
      );
      try {
        final existing = File('${dir.path}${Platform.pathSeparator}note.txt');
        await existing.writeAsString('ORIGINAL');

        // 1. skip preserves existing content
        final skipDest = LocalFileDestination(
          rootDirectory: dir.path,
          relativePath: 'note.txt',
        );
        await skipDest.writeStream(
          Stream<List<int>>.value('NEW_SKIP'.codeUnits),
          expectedTotalSize: 8,
        );
        await skipDest.finalize(conflictPolicy: FileConflictPolicy.skip);
        expect(await existing.readAsString(), 'ORIGINAL');

        // 2. rename creates note (1).txt
        final renameDest = LocalFileDestination(
          rootDirectory: dir.path,
          relativePath: 'note.txt',
        );
        await renameDest.writeStream(
          Stream<List<int>>.value('NEW_RENAMED'.codeUnits),
          expectedTotalSize: 11,
        );
        final renamedPath = await renameDest.finalize(
          conflictPolicy: FileConflictPolicy.rename,
        );
        expect(await File(renamedPath).readAsString(), 'NEW_RENAMED');
        expect(await existing.readAsString(), 'ORIGINAL');

        // 3. replace overwrites existing ONLY when explicitly requested
        final replaceDest = LocalFileDestination(
          rootDirectory: dir.path,
          relativePath: 'note.txt',
        );
        await replaceDest.writeStream(
          Stream<List<int>>.value('REPLACED'.codeUnits),
          expectedTotalSize: 8,
        );
        await replaceDest.finalize(conflictPolicy: FileConflictPolicy.replace);
        expect(await existing.readAsString(), 'REPLACED');
      } finally {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      }
    },
  );

  test(
    'LocalSend v2 interop PoC parses and serializes register and prepare-upload DTOs',
    () {
      const dto = LocalSendDeviceDto(
        alias: 'Office Desk',
        version: LocalSendProtocolConstants.protocolVersion,
        deviceModel: 'windows',
        deviceType: 'desktop',
        fingerprint: 'abc123fingerprint',
        port: 53317,
        protocol: 'http',
      );
      final parsed = LocalSendDeviceDto.tryParse(
        dto.toJson(includeAnnounce: true),
      );
      expect(parsed, isNotNull);
      expect(parsed!.alias, 'Office Desk');
      expect(parsed.port, 53317);

      final req = LocalSendPrepareUploadRequest(
        info: dto,
        files: const {
          'f1': LocalSendFileMetadataDto(
            id: 'f1',
            fileName: 'photo.png',
            size: 4096,
            fileType: 'image/png',
          ),
        },
      );
      final parsedReq = LocalSendPrepareUploadRequest.tryParse(req.toJson());
      expect(parsedReq, isNotNull);
      expect(parsedReq!.files['f1']?.fileName, 'photo.png');
    },
  );
}
