import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/files/windows_file_system_adapter.dart';
import 'package:simpleshare/core/networking/local_http_router.dart';
import 'package:simpleshare/core/networking/local_http_server.dart';
import 'package:simpleshare/core/platform/android_transfer_service.dart';
import 'package:simpleshare/core/platform/platform_info.dart';
import 'package:simpleshare/core/transfer/transfer_manager.dart';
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
  test(
    'real Chrome and Edge render SimpleShare Web and authenticate via QR token',
    () async {
      const chromePath =
          r'C:\Program Files\Google\Chrome\Application\chrome.exe';
      const edgePath =
          r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe';
      final browsers = <String>[
        if (File(chromePath).existsSync()) chromePath,
        if (File(edgePath).existsSync()) edgePath,
      ];
      if (browsers.isEmpty) {
        return;
      }

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tempRoot = await Directory.systemTemp.createTemp(
        'simpleshare_dom_',
      );

      const hostIdentity = DeviceIdentity(
        deviceId: 'host-browser-smoke',
        deviceName: 'Windows Web Host',
        platform: DevicePlatform.windows,
        protocolVersion: 1,
        capabilities: ['browser-sharing'],
      );

      int? port;
      final browserSessionManager = BrowserSessionManager(
        getIdentity: () => hostIdentity,
      );
      final transferManager = TransferManager(
        fileSystemAdapter: WindowsFileSystemAdapter(
          preferences: prefs,
          overrideRootDirectory: tempRoot.path,
        ),
        historyRepository: TransferHistoryRepository(preferences: prefs),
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
      final server = LocalHttpServer(
        router: LocalHttpRouter(
          getIdentity: () => hostIdentity,
          getPort: () => port ?? 0,
          transferManager: transferManager,
          browserWebRouter: webRouter,
        ),
      );

      try {
        port = await server.start(
          bindAddress: InternetAddress.loopbackIPv4,
          preferredPort: 0,
        );

        for (final exe in browsers) {
          final session = await browserSessionManager.startSession(
            ipAddress: '127.0.0.1',
            port: port,
          );
          final userDataDir = await Directory.systemTemp.createTemp('ss_prof_');
          try {
            final proc = await Process.run(exe, <String>[
              '--headless=new',
              '--disable-gpu',
              '--no-first-run',
              '--user-data-dir=${userDataDir.path}',
              '--virtual-time-budget=2500',
              '--dump-dom',
              session.qrShareUrl,
            ]);
            final dom = proc.stdout as String;
            expect(proc.exitCode, equals(0), reason: proc.stderr as String);
            expect(dom, contains('Connected to Windows Web Host'));
            expect(dom, contains('Send Files'));
            expect(dom, contains('Receive Files'));
            expect(browserSessionManager.currentState.clients, isNotEmpty);
          } finally {
            if (await userDataDir.exists()) {
              try {
                await userDataDir.delete(recursive: true);
              } catch (_) {}
            }
          }
        }
      } finally {
        await transferManager.dispose();
        await browserSessionManager.dispose();
        await server.stop();
        if (await tempRoot.exists()) {
          await tempRoot.delete(recursive: true);
        }
      }
    },
  );
}
