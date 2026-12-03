import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/files/file_source.dart';
import 'package:simpleshare/core/files/windows_file_system_adapter.dart';
import 'package:simpleshare/core/networking/local_http_router.dart';
import 'package:simpleshare/core/networking/local_http_server.dart';
import 'package:simpleshare/core/platform/android_transfer_service.dart';
import 'package:simpleshare/core/platform/platform_info.dart';
import 'package:simpleshare/core/transfer/transfer_integrity.dart';
import 'package:simpleshare/core/transfer/transfer_manager.dart';
import 'package:simpleshare/core/transfer/transfer_progress.dart';
import 'package:simpleshare/features/history/data/transfer_history_repository.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

class _TestPlatformInfo implements PlatformInfo {
  const _TestPlatformInfo(this.currentPlatform);

  @override
  final DevicePlatform currentPlatform;

  @override
  bool get isAndroid => false;

  @override
  bool get isWindows => true;

  @override
  String get localHostname => 'TestHost';

  @override
  bool get supportsReusePort => false;
}

Future<TransferSessionState> _waitForTerminal(
  TransferManager manager,
  String transferId,
) async {
  final current = manager.currentState.findSession(transferId);
  if (current != null && current.status.isTerminal) return current;

  await for (final state in manager.stateStream) {
    final session = state.findSession(transferId);
    if (session != null && session.status.isTerminal) {
      return session;
    }
  }
  throw StateError('Transfer stream closed before terminal state.');
}

void main() {
  group('TransferManager end-to-end streaming', () {
    late Directory tempRoot;
    late Directory senderDir;
    late Directory receiverDestDir;
    late WindowsFileSystemAdapter senderFs;
    late WindowsFileSystemAdapter receiverFs;
    late TransferHistoryRepository senderHistory;
    late TransferHistoryRepository receiverHistory;
    late TransferManager senderManager;
    late TransferManager receiverManager;
    late LocalHttpServer senderServer;
    late LocalHttpServer receiverServer;
    int? senderPort;
    int? receiverPort;

    const senderId = DeviceIdentity(
      deviceId: 'sender-win-1',
      deviceName: 'Windows Sender',
      platform: DevicePlatform.windows,
      protocolVersion: 1,
      capabilities: ['file-transfer', 'folder-transfer'],
    );
    const receiverId = DeviceIdentity(
      deviceId: 'receiver-and-1',
      deviceName: 'Android Receiver',
      platform: DevicePlatform.android,
      protocolVersion: 1,
      capabilities: ['file-transfer', 'folder-transfer'],
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      tempRoot = await Directory.systemTemp.createTemp('simpleshare_e2e_');
      senderDir = Directory(p.join(tempRoot.path, 'src'));
      receiverDestDir = Directory(p.join(tempRoot.path, 'dest'));
      await senderDir.create(recursive: true);
      await receiverDestDir.create(recursive: true);

      senderFs = WindowsFileSystemAdapter(
        preferences: prefs,
        overrideRootDirectory: senderDir.path,
      );
      receiverFs = WindowsFileSystemAdapter(
        preferences: prefs,
        overrideRootDirectory: receiverDestDir.path,
      );
      senderHistory = TransferHistoryRepository(preferences: prefs);
      receiverHistory = TransferHistoryRepository(preferences: prefs);

      const testPlatform = _TestPlatformInfo(DevicePlatform.windows);
      senderManager = TransferManager(
        fileSystemAdapter: senderFs,
        historyRepository: senderHistory,
        getIdentity: () => senderId,
        getHttpPort: () => senderPort,
        foregroundService: AndroidTransferService(platformInfo: testPlatform),
      );
      receiverManager = TransferManager(
        fileSystemAdapter: receiverFs,
        historyRepository: receiverHistory,
        getIdentity: () => receiverId,
        getHttpPort: () => receiverPort,
        foregroundService: AndroidTransferService(platformInfo: testPlatform),
      );

      senderServer = LocalHttpServer(
        router: LocalHttpRouter(
          getIdentity: () => senderId,
          getPort: () => senderPort ?? 0,
          transferManager: senderManager,
        ),
      );
      receiverServer = LocalHttpServer(
        router: LocalHttpRouter(
          getIdentity: () => receiverId,
          getPort: () => receiverPort ?? 0,
          transferManager: receiverManager,
        ),
      );

      senderPort = await senderServer.start(
        bindAddress: InternetAddress.loopbackIPv4,
        preferredPort: 0,
      );
      receiverPort = await receiverServer.start(
        bindAddress: InternetAddress.loopbackIPv4,
        preferredPort: 0,
      );
    });

    tearDown(() async {
      await senderManager.dispose();
      await receiverManager.dispose();
      await senderServer.stop();
      await receiverServer.stop();
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test(
      'transfers nested folder, empty directory, Unicode file, large 8MB file, and handles duplicate names',
      () async {
        final folder = Directory(p.join(senderDir.path, 'My Bundle'));
        final emptySub = Directory(p.join(folder.path, 'empty_folder'));
        await emptySub.create(recursive: true);

        final unicodeFile = File(p.join(folder.path, 'café notes.txt'));
        await unicodeFile.writeAsString('Unicode content: नमस्ते SimpleShare!');

        // 8 MB deterministic file streamed without loading whole file into RAM
        final largeFile = File(p.join(folder.path, 'large_video.bin'));
        final raf = await largeFile.open(mode: FileMode.write);
        final chunk = List<int>.generate(65536, (i) => i % 251);
        for (var i = 0; i < 128; i++) {
          await raf.writeFrom(chunk);
        }
        await raf.close();

        final expectedLargeHash = await TransferIntegrity.computeSha256(
          largeFile.openRead(),
        );

        final selection = await senderFs.collectFromPaths([folder.path]);

        final acceptSub = receiverManager.stateStream.listen((state) {
          for (final offer in state.pendingOffers) {
            unawaited(receiverManager.acceptIncomingTransfer(offer.transferId));
          }
        });

        final transferId = await senderManager.startOutgoingTransfer(
          peerDeviceId: receiverId.deviceId,
          peerDeviceName: receiverId.deviceName,
          peerPlatform: receiverId.platform,
          peerIp: '127.0.0.1',
          peerPort: receiverPort!,
          sources: selection.sources,
          directoryPaths: selection.directoryPaths,
        );

        final senderFinal = await _waitForTerminal(senderManager, transferId);
        final receiverFinal = await _waitForTerminal(
          receiverManager,
          transferId,
        );
        await acceptSub.cancel();

        expect(senderFinal.status, equals(TransferSessionStatus.completed));
        expect(receiverFinal.status, equals(TransferSessionStatus.completed));
        expect(senderFinal.completedFiles, equals(2));

        final receivedUnicode = File(
          p.join(receiverDestDir.path, 'My Bundle', 'café notes.txt'),
        );
        expect(await receivedUnicode.exists(), isTrue);
        expect(
          await receivedUnicode.readAsString(),
          equals('Unicode content: नमस्ते SimpleShare!'),
        );

        final receivedEmptyDir = Directory(
          p.join(receiverDestDir.path, 'My Bundle', 'empty_folder'),
        );
        expect(await receivedEmptyDir.exists(), isTrue);

        final receivedLarge = File(
          p.join(receiverDestDir.path, 'My Bundle', 'large_video.bin'),
        );
        expect(await receivedLarge.length(), equals(8 * 1024 * 1024));
        expect(
          await TransferIntegrity.computeSha256(receivedLarge.openRead()),
          equals(expectedLargeHash),
        );

        // Re-sending same file creates conflict-safe `café notes (1).txt`
        final singleSelection = await senderFs.collectFromPaths([
          unicodeFile.path,
        ]);
        // Place under same relative path to trigger conflict check on receiver.
        final conflictSource = LocalFileSource(
          fileId: 'conflict-1',
          file: unicodeFile,
          relativePath: 'My Bundle/café notes.txt',
          size: singleSelection.sources.first.size,
        );

        final acceptSub2 = receiverManager.stateStream.listen((state) {
          for (final offer in state.pendingOffers) {
            expect(offer.hasConflicts, isTrue);
            unawaited(receiverManager.acceptIncomingTransfer(offer.transferId));
          }
        });

        final tx2 = await senderManager.startOutgoingTransfer(
          peerDeviceId: receiverId.deviceId,
          peerDeviceName: receiverId.deviceName,
          peerPlatform: receiverId.platform,
          peerIp: '127.0.0.1',
          peerPort: receiverPort!,
          sources: [conflictSource],
        );
        final tx2Done = await _waitForTerminal(senderManager, tx2);
        await acceptSub2.cancel();

        expect(tx2Done.status, equals(TransferSessionStatus.completed));
        expect(
          await File(
            p.join(receiverDestDir.path, 'My Bundle', 'café notes (1).txt'),
          ).exists(),
          isTrue,
        );
      },
    );

    test(
      'handles receiver decline and transfer cancellation cleanly',
      () async {
        final sampleFile = File(p.join(senderDir.path, 'sample.txt'));
        await sampleFile.writeAsString('decline me');
        final selection = await senderFs.collectFromPaths([sampleFile.path]);

        final declineSub = receiverManager.stateStream.listen((state) {
          for (final offer in state.pendingOffers) {
            unawaited(
              receiverManager.declineIncomingTransfer(offer.transferId),
            );
          }
        });

        final declinedTx = await senderManager.startOutgoingTransfer(
          peerDeviceId: receiverId.deviceId,
          peerDeviceName: receiverId.deviceName,
          peerPlatform: receiverId.platform,
          peerIp: '127.0.0.1',
          peerPort: receiverPort!,
          sources: selection.sources,
        );

        final declinedState = await _waitForTerminal(senderManager, declinedTx);
        await declineSub.cancel();
        expect(declinedState.status, equals(TransferSessionStatus.declined));
        expect(
          await File(p.join(receiverDestDir.path, 'sample.txt')).exists(),
          isFalse,
        );

        // Cancellation while awaiting approval cleans up cleanly
        final cancelTx = await senderManager.startOutgoingTransfer(
          peerDeviceId: receiverId.deviceId,
          peerDeviceName: receiverId.deviceName,
          peerPlatform: receiverId.platform,
          peerIp: '127.0.0.1',
          peerPort: receiverPort!,
          sources: selection.sources,
        );
        await Future<void>.delayed(const Duration(milliseconds: 120));
        await senderManager.cancelTransfer(cancelTx);

        final cancelledState = await _waitForTerminal(senderManager, cancelTx);
        expect(cancelledState.status, equals(TransferSessionStatus.cancelled));
      },
    );

    test(
      'supports resume from partial staging file and rejects checksum mismatch & unauthorized uploads',
      () async {
        final resumeFile = File(p.join(senderDir.path, 'resume_target.bin'));
        final fullBytes = List<int>.generate(100000, (i) => (i * 7) % 256);
        await resumeFile.writeAsBytes(fullBytes);
        final expectedHash = await TransferIntegrity.computeSha256(
          resumeFile.openRead(),
        );

        final source = LocalFileSource(
          fileId: 'resume-file-1',
          file: resumeFile,
          relativePath: 'resume_target.bin',
          size: fullBytes.length,
        );

        // Simulate pre-existing partial staging file on receiver (first 40,000 bytes).
        final partialStage = File(
          p.join(receiverDestDir.path, 'resume_target.bin.simpleshare.part'),
        );
        await partialStage.writeAsBytes(fullBytes.sublist(0, 40000));

        // Create offer directly via HTTP to test resume + mismatch + auth!
        final client = HttpClient();
        try {
          final offerReq = await client.postUrl(
            Uri.parse(
              'http://127.0.0.1:$receiverPort${NetworkConstants.transfersOfferEndpoint}',
            ),
          );
          offerReq.headers.contentType = ContentType.json;
          offerReq.write(
            jsonEncode({
              'protocolVersion': 1,
              'transferId': 'tx-resume-1',
              'senderDeviceId': senderId.deviceId,
              'senderDeviceName': senderId.deviceName,
              'senderPlatform': 'windows',
              'senderHttpPort': senderPort,
              'manifest': {
                'transferId': 'tx-resume-1',
                'entries': [
                  {
                    'fileId': 'resume-file-1',
                    'relativePath': 'resume_target.bin',
                    'type': 'file',
                    'size': fullBytes.length,
                  },
                ],
              },
            }),
          );
          final offerResp = await offerReq.close();
          await utf8.decodeStream(offerResp);
          expect(offerResp.statusCode, equals(HttpStatus.accepted));

          // Unauthorized upload before approval -> 401
          final unauthReq = await client.putUrl(
            Uri.parse(
              'http://127.0.0.1:$receiverPort${NetworkConstants.transfersBasePath}/tx-resume-1/files/resume-file-1',
            ),
          );
          unauthReq.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer fake-token',
          );
          final unauthResp = await unauthReq.close();
          await unauthResp.drain<void>();
          expect(unauthResp.statusCode, equals(HttpStatus.unauthorized));

          // Accept on receiver -> obtain scoped uploadToken
          final acceptResult = await receiverManager.acceptIncomingTransfer(
            'tx-resume-1',
          );
          final token = acceptResult.body['uploadToken'] as String;

          // Query resume offset -> must report 40,000!
          final resumeReq = await client.postUrl(
            Uri.parse(
              'http://127.0.0.1:$receiverPort${NetworkConstants.transfersBasePath}/tx-resume-1/resume',
            ),
          );
          resumeReq.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer $token',
          );
          final resumeResp = await resumeReq.close();
          final resumeJson =
              jsonDecode(await utf8.decodeStream(resumeResp))
                  as Map<String, dynamic>;
          expect(resumeResp.statusCode, equals(HttpStatus.ok));
          expect(resumeJson['offsets']['resume-file-1'], equals(40000));

          // Upload remaining bytes from offset 40000
          final putReq = await client.putUrl(
            Uri.parse(
              'http://127.0.0.1:$receiverPort${NetworkConstants.transfersBasePath}/tx-resume-1/files/resume-file-1',
            ),
          );
          putReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
          putReq.headers.set('X-SimpleShare-Offset', '40000');
          await for (final chunk in await source.openRead(offset: 40000)) {
            putReq.add(chunk);
          }
          final putResp = await putReq.close();
          await putResp.drain<void>();
          expect(putResp.statusCode, equals(HttpStatus.ok));

          // Verify with matching SHA-256 -> succeeds and finalizes
          final verifyReq = await client.postUrl(
            Uri.parse(
              'http://127.0.0.1:$receiverPort${NetworkConstants.transfersBasePath}/tx-resume-1/files/resume-file-1/verify',
            ),
          );
          verifyReq.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer $token',
          );
          verifyReq.headers.contentType = ContentType.json;
          verifyReq.write(jsonEncode({'sha256': expectedHash}));
          final verifyResp = await verifyReq.close();
          final verifyJson =
              jsonDecode(await utf8.decodeStream(verifyResp))
                  as Map<String, dynamic>;
          expect(verifyResp.statusCode, equals(HttpStatus.ok));
          expect(verifyJson['verified'], isTrue);

          final finalFile = File(
            p.join(receiverDestDir.path, 'resume_target.bin'),
          );
          expect(await finalFile.exists(), isTrue);
          expect(await finalFile.length(), equals(fullBytes.length));
        } finally {
          client.close();
        }
      },
    );

    test('rejects SHA-256 checksum mismatch and deletes staging file', () async {
      final badFile = File(p.join(senderDir.path, 'corrupt.bin'));
      await badFile.writeAsBytes(utf8.encode('good bytes'));

      final client = HttpClient();
      try {
        final offerReq = await client.postUrl(
          Uri.parse(
            'http://127.0.0.1:$receiverPort${NetworkConstants.transfersOfferEndpoint}',
          ),
        );
        offerReq.headers.contentType = ContentType.json;
        offerReq.write(
          jsonEncode({
            'protocolVersion': 1,
            'transferId': 'tx-bad-hash',
            'senderDeviceId': senderId.deviceId,
            'senderDeviceName': senderId.deviceName,
            'senderPlatform': 'windows',
            'senderHttpPort': senderPort,
            'manifest': {
              'transferId': 'tx-bad-hash',
              'entries': [
                {
                  'fileId': 'f-bad',
                  'relativePath': 'corrupt.bin',
                  'type': 'file',
                  'size': 10,
                },
              ],
            },
          }),
        );
        final offerResp = await offerReq.close();
        await offerResp.drain<void>();

        final acceptResult = await receiverManager.acceptIncomingTransfer(
          'tx-bad-hash',
        );
        final token = acceptResult.body['uploadToken'] as String;

        final putReq = await client.putUrl(
          Uri.parse(
            'http://127.0.0.1:$receiverPort${NetworkConstants.transfersBasePath}/tx-bad-hash/files/f-bad',
          ),
        );
        putReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        putReq.add(utf8.encode('good bytes'));
        final putResp = await putReq.close();
        await putResp.drain<void>();
        expect(putResp.statusCode, equals(HttpStatus.ok));

        final verifyReq = await client.postUrl(
          Uri.parse(
            'http://127.0.0.1:$receiverPort${NetworkConstants.transfersBasePath}/tx-bad-hash/files/f-bad/verify',
          ),
        );
        verifyReq.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        verifyReq.headers.contentType = ContentType.json;
        verifyReq.write(jsonEncode({'sha256': '0' * 64}));
        final verifyResp = await verifyReq.close();
        await verifyResp.drain<void>();
        expect(verifyResp.statusCode, equals(HttpStatus.unprocessableEntity));

        expect(
          await File(p.join(receiverDestDir.path, 'corrupt.bin')).exists(),
          isFalse,
        );
        expect(
          await File(
            p.join(receiverDestDir.path, 'corrupt.bin.simpleshare.part'),
          ).exists(),
          isFalse,
        );
      } finally {
        client.close();
      }
    });
  });
}
