import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/files/file_manifest.dart';
import 'package:simpleshare/core/files/file_source.dart';
import 'package:simpleshare/core/files/windows_file_system_adapter.dart';
import 'package:simpleshare/core/networking/discovery_packet.dart';
import 'package:simpleshare/core/networking/discovery_transport.dart';
import 'package:simpleshare/core/networking/local_http_router.dart';
import 'package:simpleshare/core/networking/local_http_server.dart';
import 'package:simpleshare/core/platform/android_multicast_lock.dart';
import 'package:simpleshare/core/platform/screen_wakelock_manager.dart';
import 'package:simpleshare/core/transfer/compression_policy.dart';
import 'package:simpleshare/core/transfer/speed_tracker.dart';
import 'package:simpleshare/core/transfer/transfer_manager.dart';
import 'package:simpleshare/core/transfer/transfer_progress.dart';
import 'package:simpleshare/core/transfer/transfer_queue.dart';
import 'package:simpleshare/core/transfer/transfer_settings.dart';
import 'package:simpleshare/features/discovery/discovery_service.dart';
import 'package:simpleshare/features/history/data/transfer_history_repository.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';
import 'package:simpleshare/shared/models/discovered_device.dart';
import 'package:simpleshare/shared/utils/formatters.dart';

class _NoopLock implements MulticastLockManager {
  @override
  Future<bool> acquire() async => true;
  @override
  Future<bool> isHeld() async => false;
  @override
  Future<void> release() async {}
}

class _SpyScreenWakeLock implements ScreenWakeLockManager {
  bool _held = false;
  int acquireCount = 0;
  int releaseCount = 0;

  @override
  bool get isHeld => _held;

  @override
  Future<void> acquire() async {
    if (_held) return;
    _held = true;
    acquireCount++;
  }

  @override
  Future<void> release() async {
    if (!_held) return;
    _held = false;
    releaseCount++;
  }
}

class _FakeTransport implements DiscoveryTransport {
  final _ctrl = StreamController<IncomingDiscoveryDatagram>.broadcast();
  @override
  Stream<IncomingDiscoveryDatagram> get incomingDatagrams => _ctrl.stream;
  @override
  bool get isActive => true;
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> sendAnnouncement(List<int> payload) async {}
  Future<void> dispose() => _ctrl.close();
}

void main() {
  test('Formatters.formatSpeed uses decimal SI units (1000-based)', () {
    expect(Formatters.formatSpeed(0), '0 B/s');
    expect(Formatters.formatSpeed(1500), '1.5 KB/s');
    expect(Formatters.formatSpeed(2500000), '2.50 MB/s');
    expect(Formatters.formatSpeed(1250000000), '1.25 GB/s');
  });

  test(
    'SpeedTracker delays ETA until sufficient baseline data is observed',
    () {
      final tracker = SpeedTracker(startedAtMs: 1000);
      // Too early (300ms elapsed) -> ETA must remain null
      final early = tracker.record(
        nowMs: 1300,
        bytesTransferred: 262144,
        totalBytes: 10 * 1024 * 1024,
      );
      expect(early.estimatedRemaining, isNull);

      // After >= 1000ms and > 128 KiB -> meaningful metrics & ETA
      final steady = tracker.record(
        nowMs: 2500,
        bytesTransferred: 3 * 1024 * 1024,
        totalBytes: 10 * 1024 * 1024,
      );
      expect(steady.averageBytesPerSec, greaterThan(1000000));
      expect(steady.currentBytesPerSec, greaterThan(0));
      expect(
        steady.peakBytesPerSec,
        greaterThanOrEqualTo(steady.currentBytesPerSec),
      );
      expect(steady.estimatedRemaining, isNotNull);
    },
  );

  test(
    'SmartCompressionPolicy skips binary media/archives and allows text',
    () {
      expect(
        SmartCompressionPolicy.shouldCompress(
          compressionEnabled: false,
          fileName: 'data.json',
          fileSize: 65536,
        ),
        isFalse,
      );
      expect(
        SmartCompressionPolicy.shouldCompress(
          compressionEnabled: true,
          fileName: 'photo.jpg',
          fileSize: 500000,
        ),
        isFalse,
      );
      expect(
        SmartCompressionPolicy.shouldCompress(
          compressionEnabled: true,
          fileName: 'video.mp4',
          fileSize: 5000000,
        ),
        isFalse,
      );
      expect(
        SmartCompressionPolicy.shouldCompress(
          compressionEnabled: true,
          fileName: 'archive.zip',
          fileSize: 500000,
        ),
        isFalse,
      );
      expect(
        SmartCompressionPolicy.shouldCompress(
          compressionEnabled: true,
          fileName: 'document.pdf',
          fileSize: 500000,
        ),
        isFalse,
      );
      expect(
        SmartCompressionPolicy.shouldCompress(
          compressionEnabled: true,
          fileName: 'tiny.txt',
          fileSize: 512,
        ),
        isFalse,
      );
      expect(
        SmartCompressionPolicy.shouldCompress(
          compressionEnabled: true,
          fileName: 'manifest.json',
          fileSize: 65536,
        ),
        isTrue,
      );
    },
  );

  test(
    'TransferPathValidator rejects spoofed .simpleshare.part staging filenames',
    () {
      expect(
        TransferPathValidator.isSafeRelativePath('evil.simpleshare.part'),
        isFalse,
      );
      expect(
        TransferPathValidator.isSafeRelativePath(
          'folder/inner.SIMPLESHARE.PART',
        ),
        isFalse,
      );
    },
  );

  test(
    'TransferQueue adjusts effective concurrency under resource pressure',
    () {
      final queue = TransferQueue(maxConcurrency: 4);
      expect(queue.effectiveConcurrency, 4);
      queue.reportResourcePressure();
      queue.reportResourcePressure();
      expect(queue.effectiveConcurrency, 2);
      queue.resetPressure();
      expect(queue.effectiveConcurrency, 4);
    },
  );

  test(
    'DiscoveryService suppresses redundant UI events for unchanging peers',
    () async {
      final transport = _FakeTransport();
      final service = DiscoveryService(
        transports: <DiscoveryTransport>[transport],
        multicastLockManager: _NoopLock(),
        getIdentity: () => const DeviceIdentity(
          deviceId: 'local-1',
          deviceName: 'Local',
          platform: DevicePlatform.windows,
          protocolVersion: 1,
          capabilities: <String>['file-transfer'],
        ),
        getHttpPort: () => 45821,
      );

      final emissions = <List<DiscoveredDevice>>[];
      final sub = service.devicesStream.listen(emissions.add);
      final peerPacket = DiscoveryPacket.helloFromIdentity(
        identity: const DeviceIdentity(
          deviceId: 'peer-1',
          deviceName: 'Pixel',
          platform: DevicePlatform.android,
          protocolVersion: 1,
          capabilities: <String>['file-transfer'],
        ),
        httpPort: 45821,
      ).toBytes();

      final addr = InternetAddress('192.168.1.50');
      service.handleIncomingDatagram(peerPacket, addr);
      service.handleIncomingDatagram(peerPacket, addr);
      service.handleIncomingDatagram(peerPacket, addr);

      // Changed name should trigger second emission.
      final renamedPacket = DiscoveryPacket.helloFromIdentity(
        identity: const DeviceIdentity(
          deviceId: 'peer-1',
          deviceName: 'Pixel Renamed',
          platform: DevicePlatform.android,
          protocolVersion: 1,
          capabilities: <String>['file-transfer'],
        ),
        httpPort: 45821,
      ).toBytes();
      service.handleIncomingDatagram(renamedPacket, addr);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(emissions.length, 2);
      await sub.cancel();
      await service.dispose();
      await transport.dispose();
    },
  );

  test(
    'TransferManager compresses eligible JSON payload on wire and verifies decompressed SHA-256',
    () async {
      final root = await Directory.systemTemp.createTemp('simpleshare_comp_');
      try {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final txPrefs = await SharedPreferences.getInstance();
        final rxPrefs = await SharedPreferences.getInstance();
        final rxOut = Directory('${root.path}${Platform.pathSeparator}rx');

        final senderFs = WindowsFileSystemAdapter(
          preferences: txPrefs,
          overrideRootDirectory: '${root.path}${Platform.pathSeparator}tx',
        );
        final receiverFs = WindowsFileSystemAdapter(
          preferences: rxPrefs,
          overrideRootDirectory: rxOut.path,
        );

        const txId = DeviceIdentity(
          deviceId: 'comp-tx',
          deviceName: 'Comp Sender',
          platform: DevicePlatform.windows,
          protocolVersion: 1,
          capabilities: <String>['file-transfer'],
        );
        const rxId = DeviceIdentity(
          deviceId: 'comp-rx',
          deviceName: 'Comp Receiver',
          platform: DevicePlatform.windows,
          protocolVersion: 1,
          capabilities: <String>['file-transfer'],
        );

        int? rxPort;
        final txWake = _SpyScreenWakeLock();
        final rxWake = _SpyScreenWakeLock();
        final sender = TransferManager(
          fileSystemAdapter: senderFs,
          historyRepository: TransferHistoryRepository(preferences: txPrefs),
          getIdentity: () => txId,
          getHttpPort: () => 45001,
          screenWakeLock: txWake,
          initialSettings: const TransferSettings(
            smartCompressionEnabled: true,
          ),
        );
        final receiver = TransferManager(
          fileSystemAdapter: receiverFs,
          historyRepository: TransferHistoryRepository(preferences: rxPrefs),
          getIdentity: () => rxId,
          getHttpPort: () => rxPort,
          screenWakeLock: rxWake,
        );
        final server = LocalHttpServer(
          router: LocalHttpRouter(
            getIdentity: () => rxId,
            getPort: () => rxPort ?? 0,
            transferManager: receiver,
          ),
        );
        rxPort = await server.start(
          bindAddress: InternetAddress.loopbackIPv4,
          preferredPort: 0,
        );

        try {
          // 700 KiB (> 512 KiB small-file threshold, compressible JSON)
          final srcFile = File(
            '${root.path}${Platform.pathSeparator}logs.json',
          );
          final content = jsonEncode(
            List<Map<String, Object>>.generate(
              12000,
              (i) => {
                'index': i,
                'message': 'SimpleShare compression test entry',
              },
            ),
          );
          await srcFile.writeAsString(content);
          final size = await srcFile.length();
          expect(size, greaterThan(524288));

          final offerSeen = Completer<String>();
          final done = Completer<TransferSessionState>();
          final rxSub = receiver.stateStream.listen((st) {
            if (!offerSeen.isCompleted && st.pendingOffers.isNotEmpty) {
              offerSeen.complete(st.pendingOffers.first.transferId);
            }
          });
          final txSub = sender.stateStream.listen((st) {
            for (final s in st.sessions) {
              if (s.status.isTerminal && !done.isCompleted) {
                done.complete(s);
              }
            }
          });

          await sender.startOutgoingTransfer(
            peerDeviceId: rxId.deviceId,
            peerDeviceName: rxId.deviceName,
            peerPlatform: rxId.platform,
            peerIp: '127.0.0.1',
            peerPort: rxPort,
            sources: <FileSource>[
              LocalFileSource(
                fileId: 'json-1',
                file: srcFile,
                relativePath: 'logs.json',
                size: size,
                mimeType: 'application/json',
              ),
            ],
          );

          final offerId = await offerSeen.future;
          await receiver.acceptIncomingTransfer(offerId);
          final finalTx = await done.future;

          expect(finalTx.status, TransferSessionStatus.completed);
          expect(txWake.acquireCount, 1);
          expect(txWake.releaseCount, 1);
          expect(txWake.isHeld, isFalse);
          expect(rxWake.acquireCount, 1);
          expect(rxWake.releaseCount, 1);
          expect(rxWake.isHeld, isFalse);
          final savedFile = File(
            '${rxOut.path}${Platform.pathSeparator}logs.json',
          );
          expect(await savedFile.exists(), isTrue);
          expect(await savedFile.readAsString(), content);

          await rxSub.cancel();
          await txSub.cancel();
        } finally {
          await sender.dispose();
          await receiver.dispose();
          await server.stop();
        }
      } finally {
        if (await root.exists()) {
          await root.delete(recursive: true);
        }
      }
    },
  );
}
