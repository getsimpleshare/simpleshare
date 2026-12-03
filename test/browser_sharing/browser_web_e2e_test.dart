import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/files/file_source.dart';
import 'package:simpleshare/core/files/windows_file_system_adapter.dart';
import 'package:simpleshare/core/networking/local_http_router.dart';
import 'package:simpleshare/core/networking/local_http_server.dart';
import 'package:simpleshare/core/platform/android_transfer_service.dart';
import 'package:simpleshare/core/platform/platform_info.dart';
import 'package:simpleshare/core/transfer/transfer_integrity.dart';
import 'package:simpleshare/core/transfer/transfer_manager.dart';
import 'package:simpleshare/core/transfer/transfer_progress.dart';
import 'package:simpleshare/features/browser_sharing/data/browser_session_manager.dart';
import 'package:simpleshare/features/browser_sharing/data/browser_web_router.dart';
import 'package:simpleshare/features/history/data/transfer_history_repository.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

class _TestPlatform implements PlatformInfo {
  const _TestPlatform();

  @override
  DevicePlatform get currentPlatform => DevicePlatform.windows;

  @override
  bool get isAndroid => false;

  @override
  bool get isWindows => true;

  @override
  String get localHostname => 'WebTestHost';

  @override
  bool get supportsReusePort => false;
}

Future<ByteData> _loadDiskAsset(String assetKey) async {
  final file = File(p.join(Directory.current.path, assetKey));
  final bytes = await file.readAsBytes();
  return ByteData.sublistView(bytes);
}

void main() {
  group('SimpleShare Web end-to-end integration', () {
    late Directory tempRoot;
    late Directory hostSourceDir;
    late Directory hostDestDir;
    late BrowserSessionManager browserSessionManager;
    late TransferManager transferManager;
    late LocalHttpServer server;
    int? port;

    const hostIdentity = DeviceIdentity(
      deviceId: 'host-win-web',
      deviceName: 'Windows Web Host',
      platform: DevicePlatform.windows,
      protocolVersion: 1,
      capabilities: ['file-transfer', 'folder-transfer', 'browser-sharing'],
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      tempRoot = await Directory.systemTemp.createTemp('simpleshare_web_e2e_');
      hostSourceDir = Directory(p.join(tempRoot.path, 'src'));
      hostDestDir = Directory(p.join(tempRoot.path, 'dest'));
      await hostSourceDir.create(recursive: true);
      await hostDestDir.create(recursive: true);

      final fs = WindowsFileSystemAdapter(
        preferences: prefs,
        overrideRootDirectory: hostDestDir.path,
      );
      final history = TransferHistoryRepository(preferences: prefs);

      browserSessionManager = BrowserSessionManager(
        getIdentity: () => hostIdentity,
      );
      transferManager = TransferManager(
        fileSystemAdapter: fs,
        historyRepository: history,
        getIdentity: () => hostIdentity,
        getHttpPort: () => port,
        foregroundService: AndroidTransferService(
          platformInfo: const _TestPlatform(),
        ),
      );
      transferManager.attachBrowserEventSink(
        browserSessionManager.sendEventToClient,
      );

      final webRouter = BrowserWebRouter(
        sessionManager: browserSessionManager,
        transferManager: transferManager,
        getIdentity: () => hostIdentity,
        getPort: () => port ?? 0,
        getAllowedHosts: () async => <String>{'127.0.0.1', 'localhost'},
        assetLoader: _loadDiskAsset,
      );

      server = LocalHttpServer(
        router: LocalHttpRouter(
          getIdentity: () => hostIdentity,
          getPort: () => port ?? 0,
          transferManager: transferManager,
          browserWebRouter: webRouter,
        ),
      );
      port = await server.start(
        bindAddress: InternetAddress.loopbackIPv4,
        preferredPort: 0,
      );
    });

    tearDown(() async {
      await transferManager.dispose();
      await browserSessionManager.dispose();
      await server.stop();
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test(
      'serves web UI assets, enforces Host/Origin/CSRF/auth security, and completes browser upload & download with WebSocket events',
      () async {
        final session = await browserSessionManager.startSession(
          ipAddress: '127.0.0.1',
          port: port!,
        );

        final client = HttpClient();
        try {
          // 1. Serves HTML/JS/CSS/logo assets with security headers
          final htmlReq = await client.getUrl(
            Uri.parse('http://127.0.0.1:$port/'),
          );
          final htmlResp = await htmlReq.close();
          final htmlBody = await utf8.decodeStream(htmlResp);
          expect(htmlResp.statusCode, equals(HttpStatus.ok));
          expect(htmlBody, contains('SimpleShare Web'));
          expect(
            htmlResp.headers.value('X-Content-Type-Options'),
            equals('nosniff'),
          );
          expect(htmlResp.headers.value('X-Frame-Options'), equals('DENY'));

          final jsReq = await client.getUrl(
            Uri.parse('http://127.0.0.1:$port/web/js/app.js'),
          );
          final jsResp = await jsReq.close();
          await jsResp.drain<void>();
          expect(jsResp.statusCode, equals(HttpStatus.ok));

          // 2. Rejects mismatched Host header (DNS rebinding guard)
          final badHostReq = await client.getUrl(
            Uri.parse('http://127.0.0.1:$port/api/v1/web/session'),
          );
          badHostReq.headers.set(
            HttpHeaders.hostHeader,
            'evil.example.com:$port',
          );
          final badHostResp = await badHostReq.close();
          await badHostResp.drain<void>();
          expect(badHostResp.statusCode, equals(HttpStatus.forbidden));

          // 3. Rejects external Origin header
          final badOriginReq = await client.getUrl(
            Uri.parse('http://127.0.0.1:$port/api/v1/web/session'),
          );
          badOriginReq.headers.set('Origin', 'https://attacker.example.com');
          final badOriginResp = await badOriginReq.close();
          await badOriginResp.drain<void>();
          expect(badOriginResp.statusCode, equals(HttpStatus.forbidden));

          // 4. Connect browser client via bootstrapToken
          final connReq = await client.postUrl(
            Uri.parse('http://127.0.0.1:$port/api/v1/web/session/connect'),
          );
          connReq.headers.contentType = ContentType.json;
          connReq.write(jsonEncode({'bootstrapToken': session.bootstrapToken}));
          final connResp = await connReq.close();
          final connJson =
              jsonDecode(await utf8.decodeStream(connResp))
                  as Map<String, dynamic>;
          expect(connResp.statusCode, equals(HttpStatus.ok));
          final clientId = connJson['clientId'] as String;
          final clientToken = connJson['clientToken'] as String;
          final csrfToken = connJson['csrfToken'] as String;

          // 5. Connect WebSocket for real-time events
          final wsEvents = <Map<String, dynamic>>[];
          final socket = await WebSocket.connect(
            'ws://127.0.0.1:$port/api/v1/web/events?token=$clientToken',
          );
          final wsSub = socket.listen((data) {
            if (data is String) {
              wsEvents.add(jsonDecode(data) as Map<String, dynamic>);
            }
          });

          // 6. Browser -> Host upload (nested folder + 2 files + SHA-256 verification)
          // First check CSRF protection: missing CSRF header must return 403
          final noCsrfReq = await client.postUrl(
            Uri.parse('http://127.0.0.1:$port/api/v1/web/transfers/offer'),
          );
          noCsrfReq.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer $clientToken',
          );
          noCsrfReq.headers.contentType = ContentType.json;
          noCsrfReq.write(jsonEncode({'protocolVersion': 1}));
          final noCsrfResp = await noCsrfReq.close();
          await noCsrfResp.drain<void>();
          expect(noCsrfResp.statusCode, equals(HttpStatus.forbidden));

          // Traversal path rejected
          final badPathOffer = await client.postUrl(
            Uri.parse('http://127.0.0.1:$port/api/v1/web/transfers/offer'),
          );
          badPathOffer.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer $clientToken',
          );
          badPathOffer.headers.set('X-SimpleShare-CSRF', csrfToken);
          badPathOffer.headers.contentType = ContentType.json;
          badPathOffer.write(
            jsonEncode({
              'protocolVersion': 1,
              'transferId': 'web-bad-path',
              'manifest': {
                'transferId': 'web-bad-path',
                'entries': [
                  {
                    'fileId': 'f1',
                    'relativePath': '../escape.txt',
                    'type': 'file',
                    'size': 5,
                  },
                ],
              },
            }),
          );
          final badPathResp = await badPathOffer.close();
          await badPathResp.drain<void>();
          expect(badPathResp.statusCode, equals(HttpStatus.badRequest));

          // Valid multi-file nested folder upload offer
          final bytes1 = utf8.encode('readme from browser');
          final bytes2 = List<int>.generate(4096, (i) => i % 251);
          final hash1 = await TransferIntegrity.computeSha256(
            Stream<List<int>>.value(bytes1),
          );
          final hash2 = await TransferIntegrity.computeSha256(
            Stream<List<int>>.value(bytes2),
          );

          final acceptSub = transferManager.stateStream.listen((state) {
            for (final offer in state.pendingOffers) {
              unawaited(
                transferManager.acceptIncomingTransfer(offer.transferId),
              );
            }
          });

          final offerReq = await client.postUrl(
            Uri.parse('http://127.0.0.1:$port/api/v1/web/transfers/offer'),
          );
          offerReq.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer $clientToken',
          );
          offerReq.headers.set('X-SimpleShare-CSRF', csrfToken);
          offerReq.headers.contentType = ContentType.json;
          offerReq.write(
            jsonEncode({
              'protocolVersion': 1,
              'transferId': 'web-up-1',
              'manifest': {
                'transferId': 'web-up-1',
                'entries': [
                  {'relativePath': 'WebFolder', 'type': 'directory'},
                  {'relativePath': 'WebFolder/sub', 'type': 'directory'},
                  {
                    'fileId': 'wf1',
                    'relativePath': 'WebFolder/readme.txt',
                    'type': 'file',
                    'size': bytes1.length,
                  },
                  {
                    'fileId': 'wf2',
                    'relativePath': 'WebFolder/sub/data.bin',
                    'type': 'file',
                    'size': bytes2.length,
                  },
                ],
              },
            }),
          );
          final offerResp = await offerReq.close();
          await offerResp.drain<void>();
          expect(offerResp.statusCode, equals(HttpStatus.accepted));

          await Future<void>.delayed(const Duration(milliseconds: 120));
          await acceptSub.cancel();

          // Upload both files + verify SHA-256
          for (final item in [('wf1', bytes1, hash1), ('wf2', bytes2, hash2)]) {
            final putReq = await client.putUrl(
              Uri.parse(
                'http://127.0.0.1:$port/api/v1/web/transfers/web-up-1/files/${item.$1}',
              ),
            );
            putReq.headers.set(
              HttpHeaders.authorizationHeader,
              'Bearer $clientToken',
            );
            putReq.headers.set('X-SimpleShare-CSRF', csrfToken);
            putReq.add(item.$2);
            final putResp = await putReq.close();
            await putResp.drain<void>();
            expect(putResp.statusCode, equals(HttpStatus.ok));

            final verReq = await client.postUrl(
              Uri.parse(
                'http://127.0.0.1:$port/api/v1/web/transfers/web-up-1/files/${item.$1}/verify',
              ),
            );
            verReq.headers.set(
              HttpHeaders.authorizationHeader,
              'Bearer $clientToken',
            );
            verReq.headers.set('X-SimpleShare-CSRF', csrfToken);
            verReq.headers.contentType = ContentType.json;
            verReq.write(jsonEncode({'sha256': item.$3}));
            final verResp = await verReq.close();
            await verResp.drain<void>();
            expect(verResp.statusCode, equals(HttpStatus.ok));
          }

          expect(
            await File(
              p.join(hostDestDir.path, 'WebFolder', 'readme.txt'),
            ).readAsString(),
            equals('readme from browser'),
          );
          expect(
            await File(
              p.join(hostDestDir.path, 'WebFolder', 'sub', 'data.bin'),
            ).length(),
            equals(bytes2.length),
          );

          // 7. Host -> Browser download (unauthorized before accept, then accept + stream + ack)
          final srcFile = File(p.join(hostSourceDir.path, 'shared_doc.txt'));
          await srcFile.writeAsString('Hello from SimpleShare Native Host!');
          final expectedSrcHash = await TransferIntegrity.computeSha256(
            srcFile.openRead(),
          );

          final dlTxId = await transferManager.startOutgoingBrowserTransfer(
            browserClientId: clientId,
            browserClientName: 'Chrome on Android',
            sources: [
              LocalFileSource(
                fileId: 'dl-1',
                file: srcFile,
                relativePath: 'shared_doc.txt',
                size: await srcFile.length(),
              ),
            ],
          );

          await Future<void>.delayed(const Duration(milliseconds: 100));
          expect(wsEvents.any((e) => e['type'] == 'transfer_offer'), isTrue);

          // Download before approval must be blocked (403)
          final prematureDlReq = await client.getUrl(
            Uri.parse(
              'http://127.0.0.1:$port/api/v1/web/transfers/$dlTxId/files/dl-1?token=$clientToken',
            ),
          );
          final prematureDlResp = await prematureDlReq.close();
          await prematureDlResp.drain<void>();
          expect(prematureDlResp.statusCode, equals(HttpStatus.forbidden));

          // Browser accepts
          final acceptDlReq = await client.postUrl(
            Uri.parse(
              'http://127.0.0.1:$port/api/v1/web/transfers/$dlTxId/accept',
            ),
          );
          acceptDlReq.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer $clientToken',
          );
          acceptDlReq.headers.set('X-SimpleShare-CSRF', csrfToken);
          final acceptDlResp = await acceptDlReq.close();
          await acceptDlResp.drain<void>();
          expect(acceptDlResp.statusCode, equals(HttpStatus.ok));

          // Stream download
          final dlReq = await client.getUrl(
            Uri.parse(
              'http://127.0.0.1:$port/api/v1/web/transfers/$dlTxId/files/dl-1?token=$clientToken',
            ),
          );
          final dlResp = await dlReq.close();
          final dlBytes = await dlResp.expand((chunk) => chunk).toList();
          expect(dlResp.statusCode, equals(HttpStatus.ok));
          expect(
            utf8.decode(dlBytes),
            equals('Hello from SimpleShare Native Host!'),
          );

          // Ack with SHA-256
          final ackReq = await client.postUrl(
            Uri.parse(
              'http://127.0.0.1:$port/api/v1/web/transfers/$dlTxId/files/dl-1/ack',
            ),
          );
          ackReq.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer $clientToken',
          );
          ackReq.headers.set('X-SimpleShare-CSRF', csrfToken);
          ackReq.headers.contentType = ContentType.json;
          ackReq.write(jsonEncode({'sha256': expectedSrcHash}));
          final ackResp = await ackReq.close();
          await ackResp.drain<void>();
          expect(ackResp.statusCode, equals(HttpStatus.ok));

          final finalDlSession = transferManager.currentState.findSession(
            dlTxId,
          );
          expect(
            finalDlSession?.status,
            equals(TransferSessionStatus.completed),
          );

          // 8. Stopping session revokes tokens and closes WebSocket
          await browserSessionManager.stopSession();
          await Future<void>.delayed(const Duration(milliseconds: 100));
          expect(wsEvents.any((e) => e['type'] == 'session_ended'), isTrue);

          await wsSub.cancel();
          await socket.close();
        } finally {
          client.close();
        }
      },
    );
  });
}
