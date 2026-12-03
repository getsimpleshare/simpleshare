import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/files/file_source.dart';
import 'package:simpleshare/core/files/windows_file_system_adapter.dart';
import 'package:simpleshare/core/networking/local_http_router.dart';
import 'package:simpleshare/core/networking/local_http_server.dart';
import 'package:simpleshare/core/transfer/transfer_progress.dart';
import 'package:simpleshare/core/transfer/transfer_integrity.dart';
import 'package:simpleshare/core/transfer/transfer_manager.dart';
import 'package:simpleshare/core/transfer/transfer_settings.dart';
import 'package:simpleshare/features/browser_sharing/data/browser_session_manager.dart';
import 'package:simpleshare/features/browser_sharing/data/browser_web_router.dart';
import 'package:simpleshare/features/history/data/transfer_history_repository.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/models/device_platform.dart';

double _toDecimalMbps(int bytes, Duration elapsed) {
  final secs = elapsed.inMicroseconds / 1e6;
  if (secs <= 0) return 0;
  return (bytes / 1e6) / secs;
}

double _rssMb(int bytes) => bytes / (1024 * 1024);

Future<File> _writeRandomishFile(File file, int totalBytes) async {
  await file.parent.create(recursive: true);
  final raf = await file.open(mode: FileMode.writeOnly);
  try {
    const blockSize = 1024 * 1024;
    final pattern = Uint8List(blockSize);
    final rng = Random(42);
    for (var i = 0; i < pattern.length; i++) {
      pattern[i] = rng.nextInt(256);
    }
    var remaining = totalBytes;
    while (remaining > 0) {
      final chunkLen = remaining > blockSize ? blockSize : remaining;
      if (chunkLen == blockSize) {
        await raf.writeFrom(pattern);
      } else {
        await raf.writeFrom(pattern, 0, chunkLen);
      }
      remaining -= chunkLen;
    }
    await raf.flush();
  } finally {
    await raf.close();
  }
  return file;
}

Future<int> _readWithChunkSize(File file, int chunkSize) async {
  final raf = await file.open(mode: FileMode.read);
  final buffer = Uint8List(chunkSize);
  var total = 0;
  try {
    while (true) {
      final read = await raf.readInto(buffer);
      if (read <= 0) break;
      total += read;
    }
  } finally {
    await raf.close();
  }
  return total;
}

Future<String> _hashWithChunkSize(File file, int chunkSize) async {
  final raf = await file.open(mode: FileMode.read);
  final hasher = StreamingSha256Sink();
  final buffer = Uint8List(chunkSize);
  try {
    while (true) {
      final read = await raf.readInto(buffer);
      if (read <= 0) break;
      hasher.add(
        read == chunkSize ? buffer : Uint8List.sublistView(buffer, 0, read),
      );
    }
  } finally {
    await raf.close();
  }
  return hasher.close();
}

Future<
  ({
    TransferManager sender,
    TransferManager receiver,
    LocalHttpServer senderServer,
    LocalHttpServer receiverServer,
    BrowserSessionManager browserSessionManager,
    WindowsFileSystemAdapter senderFs,
    int receiverPort,
  })
>
_createHarness(Directory root) async {
  final senderPrefs = _InMemorySharedPreferences();
  final receiverPrefs = _InMemorySharedPreferences();

  final senderFs = WindowsFileSystemAdapter(
    preferences: senderPrefs,
    overrideRootDirectory: '${root.path}${Platform.pathSeparator}sender_out',
  );
  final receiverFs = WindowsFileSystemAdapter(
    preferences: receiverPrefs,
    overrideRootDirectory: '${root.path}${Platform.pathSeparator}receiver_in',
  );

  const senderIdentity = DeviceIdentity(
    deviceId: 'bench-sender-1',
    deviceName: 'Bench Sender',
    platform: DevicePlatform.windows,
    protocolVersion: 1,
    capabilities: <String>[
      'file-transfer',
      'folder-transfer',
      'browser-sharing',
    ],
  );
  const receiverIdentity = DeviceIdentity(
    deviceId: 'bench-receiver-1',
    deviceName: 'Bench Receiver',
    platform: DevicePlatform.windows,
    protocolVersion: 1,
    capabilities: <String>[
      'file-transfer',
      'folder-transfer',
      'browser-sharing',
    ],
  );

  int? senderPort;
  int? receiverPort;

  final senderManager = TransferManager(
    fileSystemAdapter: senderFs,
    historyRepository: TransferHistoryRepository(preferences: senderPrefs),
    getIdentity: () => senderIdentity,
    getHttpPort: () => senderPort,
  );
  final receiverManager = TransferManager(
    fileSystemAdapter: receiverFs,
    historyRepository: TransferHistoryRepository(preferences: receiverPrefs),
    getIdentity: () => receiverIdentity,
    getHttpPort: () => receiverPort,
  );

  final browserSessionManager = BrowserSessionManager(
    getIdentity: () => senderIdentity,
  );
  senderManager.attachBrowserEventSink(browserSessionManager.sendEventToClient);

  final senderBrowserRouter = BrowserWebRouter(
    sessionManager: browserSessionManager,
    transferManager: senderManager,
    getIdentity: () => senderIdentity,
    getPort: () => senderPort ?? 0,
    getAllowedHosts: () async => <String>{'127.0.0.1', 'localhost'},
  );

  final senderServer = LocalHttpServer(
    router: LocalHttpRouter(
      getIdentity: () => senderIdentity,
      getPort: () => senderPort ?? 0,
      transferManager: senderManager,
      browserWebRouter: senderBrowserRouter,
    ),
  );
  final receiverServer = LocalHttpServer(
    router: LocalHttpRouter(
      getIdentity: () => receiverIdentity,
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

  return (
    sender: senderManager,
    receiver: receiverManager,
    senderServer: senderServer,
    receiverServer: receiverServer,
    browserSessionManager: browserSessionManager,
    senderFs: senderFs,
    receiverPort: receiverPort,
  );
}

Future<TransferSessionState> _runNativeTransfer({
  required TransferManager sender,
  required TransferManager receiver,
  required int receiverPort,
  required List<FileSource> sources,
  List<String> directoryPaths = const <String>[],
  required String label,
}) async {
  final existingTxIds = sender.currentState.sessions
      .map((s) => s.transferId)
      .toSet();
  final existingRxIds = receiver.currentState.sessions
      .map((s) => s.transferId)
      .toSet();

  final offerAppeared = Completer<String>();
  final receiverDone = Completer<TransferSessionState>();
  final senderDone = Completer<TransferSessionState>();

  String? targetTxId;

  final rxSub = receiver.stateStream.listen((state) {
    if (!offerAppeared.isCompleted) {
      for (final o in state.pendingOffers) {
        if (!existingRxIds.contains(o.transferId)) {
          offerAppeared.complete(o.transferId);
          break;
        }
      }
    }
    if (offerAppeared.isCompleted && !receiverDone.isCompleted) {
      for (final s in state.sessions) {
        if (!existingRxIds.contains(s.transferId) && s.status.isTerminal) {
          receiverDone.complete(s);
          break;
        }
      }
    }
  });
  final txSub = sender.stateStream.listen((state) {
    for (final s in state.sessions) {
      if ((targetTxId != null
              ? s.transferId == targetTxId
              : !existingTxIds.contains(s.transferId)) &&
          s.status.isTerminal &&
          !senderDone.isCompleted) {
        senderDone.complete(s);
      }
    }
  });

  final startRss = ProcessInfo.currentRss;
  final totalStopwatch = Stopwatch()..start();

  final transferId = await sender.startOutgoingTransfer(
    peerDeviceId: 'bench-receiver-1',
    peerDeviceName: 'Bench Receiver',
    peerPlatform: DevicePlatform.windows,
    peerIp: '127.0.0.1',
    peerPort: receiverPort,
    sources: sources,
    directoryPaths: directoryPaths,
  );
  targetTxId = transferId;
  for (final s in sender.currentState.sessions) {
    if (s.transferId == transferId &&
        s.status.isTerminal &&
        !senderDone.isCompleted) {
      senderDone.complete(s);
    }
  }

  final incomingId = await offerAppeared.future.timeout(
    const Duration(seconds: 15),
  );
  final setupElapsed = totalStopwatch.elapsed;

  final dataStopwatch = Stopwatch()..start();
  await receiver.acceptIncomingTransfer(incomingId);

  final finalSender = await senderDone.future.timeout(
    const Duration(minutes: 5),
  );
  await receiverDone.future.timeout(const Duration(minutes: 5));
  dataStopwatch.stop();
  totalStopwatch.stop();

  await rxSub.cancel();
  await txSub.cancel();

  final endRss = ProcessInfo.currentRss;
  final peakRss = ProcessInfo.maxRss;

  expect(finalSender.transferId, transferId);
  expect(finalSender.status, TransferSessionStatus.completed);

  final bytes = finalSender.totalBytes;
  final totalMbps = _toDecimalMbps(bytes, totalStopwatch.elapsed);
  final dataMbps = _toDecimalMbps(bytes, dataStopwatch.elapsed);
  // ignore: avoid_print
  print(
    '[BENCH] $label | files=${finalSender.totalFiles} | bytes=$bytes '
    '| setup=${setupElapsed.inMilliseconds}ms '
    '| data=${dataStopwatch.elapsedMilliseconds}ms '
    '| total=${totalStopwatch.elapsedMilliseconds}ms '
    '| dataSpeed=${dataMbps.toStringAsFixed(2)} MB/s '
    '| overallSpeed=${totalMbps.toStringAsFixed(2)} MB/s '
    '| rss=${_rssMb(startRss).toStringAsFixed(1)}->${_rssMb(endRss).toStringAsFixed(1)} MB '
    '| maxRss=${_rssMb(peakRss).toStringAsFixed(1)} MB',
  );
  return finalSender;
}

void main() {
  test(
    'SimpleShare transfer performance benchmark suite',
    () async {
      final tempRoot = await Directory.systemTemp.createTemp(
        'simpleshare_bench_',
      );
      // ignore: avoid_print
      print(
        '=== BENCHMARK ENV ===\n'
        'OS: ${Platform.operatingSystemVersion}\n'
        'Dart: ${Platform.version}\n'
        'CPUs: ${Platform.numberOfProcessors}\n'
        'Temp: ${tempRoot.path}\n'
        'Initial RSS: ${_rssMb(ProcessInfo.currentRss).toStringAsFixed(1)} MB',
      );

      try {
        // 1. Disk write / read / SHA-256 micro-benchmarks (256 MB)
        const benchBytes = 256 * 1024 * 1024;
        final bigFile = File(
          '${tempRoot.path}${Platform.pathSeparator}disk_256mb.bin',
        );
        final writeSw = Stopwatch()..start();
        await _writeRandomishFile(bigFile, benchBytes);
        writeSw.stop();
        // ignore: avoid_print
        print(
          '[DISK_WRITE] 256 MiB ($benchBytes B): ${writeSw.elapsedMilliseconds}ms '
          '(${_toDecimalMbps(benchBytes, writeSw.elapsed).toStringAsFixed(2)} MB/s)',
        );

        for (final chunkKb in const <int>[64, 256, 512, 1024]) {
          final readSw = Stopwatch()..start();
          await _readWithChunkSize(bigFile, chunkKb * 1024);
          readSw.stop();

          final hashSw = Stopwatch()..start();
          await _hashWithChunkSize(bigFile, chunkKb * 1024);
          hashSw.stop();
          // ignore: avoid_print
          print(
            '[DISK_READ+HASH chunk=${chunkKb}KB] '
            'read=${readSw.elapsedMilliseconds}ms (${_toDecimalMbps(benchBytes, readSw.elapsed).toStringAsFixed(2)} MB/s) '
            '| read+sha256=${hashSw.elapsedMilliseconds}ms (${_toDecimalMbps(benchBytes, hashSw.elapsed).toStringAsFixed(2)} MB/s)',
          );
        }

        // Compare baseline File.openRead() + TransferIntegrity.computeSha256
        final baseHashSw = Stopwatch()..start();
        await TransferIntegrity.computeSha256(bigFile.openRead());
        baseHashSw.stop();
        // ignore: avoid_print
        print(
          '[BASELINE_STREAM_HASH File.openRead] 256 MiB: ${baseHashSw.elapsedMilliseconds}ms '
          '(${_toDecimalMbps(benchBytes, baseHashSw.elapsed).toStringAsFixed(2)} MB/s)',
        );

        // 2. Folder enumeration / manifest prep (1,000 small files across 20 dirs)
        final manyDir = Directory(
          '${tempRoot.path}${Platform.pathSeparator}many_1000',
        );
        for (var d = 0; d < 20; d++) {
          final sub = Directory(
            '${manyDir.path}${Platform.pathSeparator}dir_$d',
          );
          await sub.create(recursive: true);
          for (var f = 0; f < 50; f++) {
            await File(
              '${sub.path}${Platform.pathSeparator}item_$f.txt',
            ).writeAsString('SimpleShare small test payload $d-$f\n' * 80);
          }
        }
        final enumFs = WindowsFileSystemAdapter(
          preferences: _InMemorySharedPreferences(),
        );
        final enumSw = Stopwatch()..start();
        final collected = await enumFs.collectFromPaths(<String>[manyDir.path]);
        enumSw.stop();
        // ignore: avoid_print
        print(
          '[MANIFEST_ENUM] ${collected.sources.length} files / ${collected.directoryPaths.length} dirs: '
          '${enumSw.elapsedMilliseconds}ms '
          '(${(collected.sources.length / (enumSw.elapsedMicroseconds / 1e6)).toStringAsFixed(0)} files/s)',
        );

        // 3. End-to-end transfers across scenarios
        final h = await _createHarness(tempRoot);
        try {
          // 3a. Single tiny file (1 KB)
          final smallFile = await _writeRandomishFile(
            File('${tempRoot.path}${Platform.pathSeparator}small_1kb.bin'),
            1024,
          );
          await _runNativeTransfer(
            sender: h.sender,
            receiver: h.receiver,
            receiverPort: h.receiverPort,
            sources: <FileSource>[
              LocalFileSource(
                fileId: 'f-1kb',
                file: smallFile,
                relativePath: 'small_1kb.bin',
                size: 1024,
              ),
            ],
            label: 'SMALL_1KB',
          );

          // 3b. Medium file (64 MiB)
          final medFile = await _writeRandomishFile(
            File('${tempRoot.path}${Platform.pathSeparator}medium_64mb.bin'),
            64 * 1024 * 1024,
          );
          await _runNativeTransfer(
            sender: h.sender,
            receiver: h.receiver,
            receiverPort: h.receiverPort,
            sources: <FileSource>[
              LocalFileSource(
                fileId: 'f-64mb',
                file: medFile,
                relativePath: 'medium_64mb.bin',
                size: 64 * 1024 * 1024,
              ),
            ],
            label: 'MEDIUM_64MIB',
          );

          // 3c. Large file (512 MiB)
          final large512 = await _writeRandomishFile(
            File('${tempRoot.path}${Platform.pathSeparator}large_512mb.bin'),
            512 * 1024 * 1024,
          );
          await _runNativeTransfer(
            sender: h.sender,
            receiver: h.receiver,
            receiverPort: h.receiverPort,
            sources: <FileSource>[
              LocalFileSource(
                fileId: 'f-512mb',
                file: large512,
                relativePath: 'large_512mb.bin',
                size: 512 * 1024 * 1024,
              ),
            ],
            label: 'LARGE_512MIB',
          );

          // 3d. Many small files (300 files x ~3 KB nested)
          final subset300 = collected.sources.take(300).toList(growable: false);
          await _runNativeTransfer(
            sender: h.sender,
            receiver: h.receiver,
            receiverPort: h.receiverPort,
            sources: subset300,
            directoryPaths: collected.directoryPaths,
            label: 'MANY_SMALL_300',
          );

          // 3e. Large 1 GiB file
          final large1gb = await _writeRandomishFile(
            File('${tempRoot.path}${Platform.pathSeparator}large_1gb.bin'),
            1024 * 1024 * 1024,
          );
          await _runNativeTransfer(
            sender: h.sender,
            receiver: h.receiver,
            receiverPort: h.receiverPort,
            sources: <FileSource>[
              LocalFileSource(
                fileId: 'f-1gb',
                file: large1gb,
                relativePath: 'large_1gb.bin',
                size: 1024 * 1024 * 1024,
              ),
            ],
            label: 'LARGE_1GIB',
          );

          // 3f. Buffer/chunk size sweep (256 KiB vs 512 KiB vs 1024 KiB on 128 MiB)
          final sweepFile = await _writeRandomishFile(
            File('${tempRoot.path}${Platform.pathSeparator}sweep_128mb.bin'),
            128 * 1024 * 1024,
          );
          for (final chunkBytes in const <int>[262144, 524288, 1048576]) {
            h.sender.updateSettings(
              TransferSettings(chunkSizeBytes: chunkBytes),
            );
            h.receiver.updateSettings(
              TransferSettings(chunkSizeBytes: chunkBytes),
            );
            await _runNativeTransfer(
              sender: h.sender,
              receiver: h.receiver,
              receiverPort: h.receiverPort,
              sources: <FileSource>[
                LocalFileSource(
                  fileId: 'sweep-$chunkBytes',
                  file: sweepFile,
                  relativePath: 'sweep_${chunkBytes ~/ 1024}kb.bin',
                  size: 128 * 1024 * 1024,
                ),
              ],
              label: 'SWEEP_128MIB_${chunkBytes ~/ 1024}KB',
            );
          }

          // 3g. Concurrency sweep (1 vs 2 vs 4 vs 6 workers on 300 small files)
          for (final workers in const <int>[1, 2, 4, 6]) {
            h.sender.updateSettings(
              TransferSettings(
                maxConcurrentFiles: workers,
                chunkSizeBytes: 524288,
              ),
            );
            h.receiver.updateSettings(
              TransferSettings(
                maxConcurrentFiles: workers,
                chunkSizeBytes: 524288,
              ),
            );
            await _runNativeTransfer(
              sender: h.sender,
              receiver: h.receiver,
              receiverPort: h.receiverPort,
              sources: subset300,
              directoryPaths: collected.directoryPaths,
              label: 'CONCURRENCY_${workers}_300FILES',
            );
          }
          h.sender.updateSettings(const TransferSettings());
          h.receiver.updateSettings(const TransferSettings());

          // 3h. Smart compression comparison on 16 MiB JSON text
          final jsonFile = File(
            '${tempRoot.path}${Platform.pathSeparator}comp_16mb.json',
          );
          final jsonLine =
              '{"device":"SimpleShare","event":"benchmark","ok":true,"payload":"0123456789abcdef"}\n';
          await jsonFile.writeAsString(jsonLine * 175000);
          final jsonSize = await jsonFile.length();

          h.sender.updateSettings(
            const TransferSettings(smartCompressionEnabled: false),
          );
          await _runNativeTransfer(
            sender: h.sender,
            receiver: h.receiver,
            receiverPort: h.receiverPort,
            sources: <FileSource>[
              LocalFileSource(
                fileId: 'json-raw',
                file: jsonFile,
                relativePath: 'comp_16mb_raw.json',
                size: jsonSize,
                mimeType: 'application/json',
              ),
            ],
            label: 'TEXT_JSON_16MB_RAW',
          );

          h.sender.updateSettings(
            const TransferSettings(smartCompressionEnabled: true),
          );
          await _runNativeTransfer(
            sender: h.sender,
            receiver: h.receiver,
            receiverPort: h.receiverPort,
            sources: <FileSource>[
              LocalFileSource(
                fileId: 'json-gzip',
                file: jsonFile,
                relativePath: 'comp_16mb_gzip.json',
                size: jsonSize,
                mimeType: 'application/json',
              ),
            ],
            label: 'TEXT_JSON_16MB_GZIP',
          );
          h.sender.updateSettings(const TransferSettings());

          // 3i. Browser download streaming (128 MiB via BrowserWebRouter)
          final session = await h.browserSessionManager.startSession(
            ipAddress: '127.0.0.1',
            port: h.senderServer.port!,
          );
          final authRes = h.browserSessionManager.connectClient(
            body: <String, dynamic>{'bootstrapToken': session.bootstrapToken},
            remoteIp: '127.0.0.1',
            userAgent: 'BenchmarkClient/1.0',
          );
          final clientId = authRes.body['clientId'] as String;
          final clientName = authRes.body['clientName'] as String;
          final clientToken = authRes.body['clientToken'] as String;
          final dlFile = await _writeRandomishFile(
            File('${tempRoot.path}${Platform.pathSeparator}browser_128mb.bin'),
            128 * 1024 * 1024,
          );
          final browserSw = Stopwatch()..start();
          final browserTxId = await h.sender.startOutgoingBrowserTransfer(
            browserClientId: clientId,
            browserClientName: clientName,
            sources: <FileSource>[
              LocalFileSource(
                fileId: 'f-browser-128',
                file: dlFile,
                relativePath: 'browser_128mb.bin',
                size: 128 * 1024 * 1024,
              ),
            ],
            directoryPaths: const <String>[],
          );
          await h.sender.acceptBrowserDownloadTransfer(
            transferId: browserTxId,
            browserClientId: clientId,
          );
          final dlClient = HttpClient();
          try {
            final dlReq = await dlClient.getUrl(
              Uri.parse(
                'http://127.0.0.1:${h.senderServer.port}/api/v1/web/transfers/$browserTxId/files/f-browser-128',
              ),
            );
            dlReq.headers.set('Host', '127.0.0.1:${h.senderServer.port}');
            dlReq.headers.set('Authorization', 'Bearer $clientToken');
            final dlResp = await dlReq.close();
            final sink = _ByteCounterDigest();
            await for (final c in dlResp) {
              sink.add(c);
            }
            browserSw.stop();
            // ignore: avoid_print
            print(
              '[BROWSER_DL_128MIB] ${dlResp.statusCode} bytes=${sink.count} '
              '| time=${browserSw.elapsedMilliseconds}ms '
              '| speed=${_toDecimalMbps(sink.count, browserSw.elapsed).toStringAsFixed(2)} MB/s',
            );
          } finally {
            dlClient.close(force: true);
          }
        } finally {
          await h.sender.dispose();
          await h.receiver.dispose();
          await h.senderServer.stop();
          await h.receiverServer.stop();
          await h.browserSessionManager.dispose();
        }
      } finally {
        if (await tempRoot.exists()) {
          await tempRoot.delete(recursive: true);
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

class _ByteCounterDigest {
  int count = 0;
  void add(List<int> bytes) => count += bytes.length;
}

class _InMemorySharedPreferences implements SharedPreferences {
  final Map<String, Object> _store = <String, Object>{};

  @override
  String? getString(String key) => _store[key] as String?;

  @override
  Future<bool> setString(String key, String value) async {
    _store[key] = value;
    return true;
  }

  @override
  List<String>? getStringList(String key) => _store[key] as List<String>?;

  @override
  Future<bool> setStringList(String key, List<String> value) async {
    _store[key] = value;
    return true;
  }

  @override
  int? getInt(String key) => _store[key] as int?;

  @override
  Future<bool> setInt(String key, int value) async {
    _store[key] = value;
    return true;
  }

  @override
  bool? getBool(String key) => _store[key] as bool?;

  @override
  Future<bool> setBool(String key, bool value) async {
    _store[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    _store.remove(key);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
