import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/files/file_manifest.dart';
import 'package:simpleshare/core/transfer/transfer_integrity.dart';

/// How incoming filename collisions against existing files should be handled
/// once the receiver explicitly accepts the transfer.
enum FileConflictPolicy {
  rename('Keep Both (Rename)'),
  skip('Skip Existing'),
  replace('Replace Existing');

  const FileConflictPolicy(this.label);
  final String label;
}

/// Platform-agnostic writable destination for an incoming file.
///
/// Writes into a `.simpleshare.part` staging entry and finalizes only after
/// SHA-256 verification succeeds.
abstract interface class FileDestination {
  String get relativePath;

  Future<int> getExistingPartialSize();

  /// Streams [stream] to the staging target starting at [offset].
  /// Returns the SHA-256 hex digest of the **complete** staged file.
  Future<FileWriteResult> writeStream(
    Stream<List<int>> stream, {
    int offset = 0,
    required int expectedTotalSize,
    int bufferSize = NetworkConstants.defaultWriteBufferBytes,
    bool isGzipEncoded = false,
    void Function(int totalBytesWritten)? onProgress,
    bool Function()? isCancelled,
  });

  Future<String> finalize({
    FileConflictPolicy conflictPolicy = FileConflictPolicy.rename,
  });
  Future<void> abort();
}

class FileWriteResult {
  const FileWriteResult({
    required this.totalBytesOnDisk,
    required this.sha256Hex,
  });

  final int totalBytesOnDisk;
  final String sha256Hex;
}

/// Filesystem-backed [FileDestination] for Windows / standard `dart:io`.
/// Uses a reusable write buffer to coalesce small network packets into large
/// sequential writes while keeping RAM usage strictly `O(bufferSize)`.
class LocalFileDestination implements FileDestination {
  LocalFileDestination({
    required this.rootDirectory,
    required this.relativePath,
  });

  static const String partSuffix = '.simpleshare.part';

  final String rootDirectory;

  @override
  final String relativePath;

  File? _partFile;
  bool _finalized = false;

  File _resolveTargetFile() {
    final safePath = TransferPathValidator.resolveSafeLocalPath(
      rootDirectory,
      relativePath,
    );
    return File(safePath);
  }

  File _resolvePartFile() {
    final target = _resolveTargetFile();
    return File('${target.path}$partSuffix');
  }

  @override
  Future<int> getExistingPartialSize() async {
    final part = _resolvePartFile();
    if (!await part.exists()) return 0;
    return part.length();
  }

  @override
  Future<FileWriteResult> writeStream(
    Stream<List<int>> stream, {
    int offset = 0,
    required int expectedTotalSize,
    int bufferSize = NetworkConstants.defaultWriteBufferBytes,
    bool isGzipEncoded = false,
    void Function(int totalBytesWritten)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final part = _resolvePartFile();
    _partFile = part;
    await part.parent.create(recursive: true);

    if (offset == 0) {
      // FileMode.writeOnly truncates/creates atomically without extra stat calls.
    } else {
      final existingLength = await part.exists() ? await part.length() : 0;
      if (offset > existingLength) {
        throw StateError(
          'Cannot resume from offset $offset when partial file is $existingLength bytes.',
        );
      }
    }

    final mode = offset > 0 ? FileMode.writeOnlyAppend : FileMode.writeOnly;
    final raf = await part.open(mode: mode);
    if (offset > 0) {
      final existingLength = await raf.length();
      if (existingLength != offset) {
        await raf.truncate(offset);
        await raf.setPosition(offset);
      }
    }

    final safeBufSize = bufferSize.clamp(65536, 1048576);
    final writeBuffer = Uint8List(safeBufSize);
    var buffered = 0;

    final inlineHasher = offset == 0 ? StreamingSha256Sink() : null;
    var totalWritten = offset;
    final decodedStream = isGzipEncoded ? gzip.decoder.bind(stream) : stream;

    try {
      await for (final chunk in decodedStream) {
        if (isCancelled?.call() ?? false) {
          throw const TransferCancelledException();
        }
        if (chunk.isEmpty) continue;
        if (totalWritten + chunk.length > expectedTotalSize) {
          throw StateError(
            'Incoming stream exceeded declared file size ($expectedTotalSize bytes).',
          );
        }

        inlineHasher?.add(chunk);

        var chunkOffset = 0;
        while (chunkOffset < chunk.length) {
          final space = safeBufSize - buffered;
          final take = (chunk.length - chunkOffset) < space
              ? (chunk.length - chunkOffset)
              : space;
          writeBuffer.setRange(buffered, buffered + take, chunk, chunkOffset);
          buffered += take;
          chunkOffset += take;

          if (buffered == safeBufSize) {
            await raf.writeFrom(writeBuffer);
            buffered = 0;
          }
        }

        totalWritten += chunk.length;
        onProgress?.call(totalWritten);
      }

      if (buffered > 0) {
        await raf.writeFrom(writeBuffer, 0, buffered);
        buffered = 0;
      }
      // Flush disk write buffers on larger/resumed files; avoid FlushFileBuffers
      // stalls across thousands of tiny files.
      if (offset > 0 ||
          totalWritten > NetworkConstants.smallFileInlineVerifyThresholdBytes) {
        await raf.flush();
      }
    } catch (_) {
      inlineHasher?.discard();
      rethrow;
    } finally {
      await raf.close();
    }

    final shaHex = inlineHasher != null
        ? inlineHasher.close()
        : await TransferIntegrity.computeFileSha256(part);

    return FileWriteResult(totalBytesOnDisk: totalWritten, sha256Hex: shaHex);
  }

  @override
  Future<String> finalize({
    FileConflictPolicy conflictPolicy = FileConflictPolicy.rename,
  }) async {
    if (_finalized) {
      return _resolveTargetFile().path;
    }
    final part = _partFile ?? _resolvePartFile();
    final desiredTarget = _resolveTargetFile();

    if (await desiredTarget.exists()) {
      switch (conflictPolicy) {
        case FileConflictPolicy.skip:
          await abort();
          _finalized = true;
          return desiredTarget.path;
        case FileConflictPolicy.replace:
          await desiredTarget.delete();
          await part.rename(desiredTarget.path);
          _finalized = true;
          return desiredTarget.path;
        case FileConflictPolicy.rename:
          final resolvedTarget = await _resolveConflictFreeTarget(
            desiredTarget,
          );
          await part.rename(resolvedTarget.path);
          _finalized = true;
          return resolvedTarget.path;
      }
    }

    await part.rename(desiredTarget.path);
    _finalized = true;
    return desiredTarget.path;
  }

  @override
  Future<void> abort() async {
    if (_finalized) return;
    final part = _partFile ?? _resolvePartFile();
    try {
      if (await part.exists()) {
        await part.delete();
      }
    } catch (_) {
      // Best-effort cleanup of abandoned partial files.
    }
  }

  Future<File> _resolveConflictFreeTarget(File desired) async {
    if (!await desired.exists()) return desired;

    final dir = desired.parent.path;
    final ext = p.extension(desired.path);
    final stem = p.basenameWithoutExtension(desired.path);
    var counter = 1;
    while (counter < 1000) {
      final candidate = File(p.join(dir, '$stem ($counter)$ext'));
      if (!await candidate.exists()) {
        return candidate;
      }
      counter++;
    }
    return File(
      p.join(dir, '${stem}_${DateTime.now().millisecondsSinceEpoch}$ext'),
    );
  }
}

/// Android Storage Access Framework (SAF) [FileDestination].
/// Coalesces small HTTP packets before crossing `MethodChannel` and uses native
/// Kotlin `MessageDigest` hashing (including existing partial prefix on resume).
class AndroidSafFileDestination implements FileDestination {
  AndroidSafFileDestination({
    required this.treeUri,
    required this.relativePath,
    required this.mimeType,
    required MethodChannel channel,
  }) : _channel = channel;

  final String treeUri;

  @override
  final String relativePath;

  final String mimeType;
  final MethodChannel _channel;

  int? _streamId;
  bool _finalized = false;

  @override
  Future<int> getExistingPartialSize() async {
    final length = await _channel.invokeMethod<int>(
      'getPartialLength',
      <String, dynamic>{'treeUri': treeUri, 'relativePath': relativePath},
    );
    return length ?? 0;
  }

  @override
  Future<FileWriteResult> writeStream(
    Stream<List<int>> stream, {
    int offset = 0,
    required int expectedTotalSize,
    int bufferSize = NetworkConstants.defaultWriteBufferBytes,
    bool isGzipEncoded = false,
    void Function(int totalBytesWritten)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final streamId = await _channel.invokeMethod<int>(
      'openWrite',
      <String, dynamic>{
        'treeUri': treeUri,
        'relativePath': relativePath,
        'appendOffset': offset,
      },
    );
    if (streamId == null) {
      throw StateError('Unable to open SAF destination stream.');
    }
    _streamId = streamId;

    final safeBufSize = bufferSize.clamp(65536, 1048576);
    final writeBuffer = Uint8List(safeBufSize);
    var buffered = 0;

    // Keep fallback incremental hasher when running against mock channels in unit tests.
    final fallbackHasher = offset == 0 ? StreamingSha256Sink() : null;
    var totalWritten = offset;
    final decodedStream = isGzipEncoded ? gzip.decoder.bind(stream) : stream;

    try {
      await for (final chunk in decodedStream) {
        if (isCancelled?.call() ?? false) {
          throw const TransferCancelledException();
        }
        if (chunk.isEmpty) continue;
        if (totalWritten + chunk.length > expectedTotalSize) {
          throw StateError('Incoming stream exceeded declared file size.');
        }
        fallbackHasher?.add(chunk);

        var chunkOffset = 0;
        while (chunkOffset < chunk.length) {
          final space = safeBufSize - buffered;
          final take = (chunk.length - chunkOffset) < space
              ? (chunk.length - chunkOffset)
              : space;
          writeBuffer.setRange(buffered, buffered + take, chunk, chunkOffset);
          buffered += take;
          chunkOffset += take;

          if (buffered == safeBufSize) {
            await _channel.invokeMethod<bool>('writeChunk', <String, dynamic>{
              'streamId': streamId,
              'data': writeBuffer,
            });
            buffered = 0;
          }
        }

        totalWritten += chunk.length;
        onProgress?.call(totalWritten);
      }

      if (buffered > 0) {
        await _channel.invokeMethod<bool>('writeChunk', <String, dynamic>{
          'streamId': streamId,
          'data': Uint8List.fromList(
            Uint8List.sublistView(writeBuffer, 0, buffered),
          ),
        });
        buffered = 0;
      }
    } catch (_) {
      fallbackHasher?.discard();
      rethrow;
    }

    String? nativeSha;
    try {
      nativeSha = await _channel.invokeMethod<String>(
        'getWriteSha256',
        <String, dynamic>{'streamId': streamId},
      );
    } on MissingPluginException {
      nativeSha = null;
    }

    final shaHex = (nativeSha != null && nativeSha.isNotEmpty)
        ? nativeSha
        : (fallbackHasher != null
              ? fallbackHasher.close()
              : throw StateError(
                  'Native SAF SHA-256 hash is required when resuming.',
                ));
    fallbackHasher?.discard();

    return FileWriteResult(totalBytesOnDisk: totalWritten, sha256Hex: shaHex);
  }

  @override
  Future<String> finalize({
    FileConflictPolicy conflictPolicy = FileConflictPolicy.rename,
  }) async {
    final streamId = _streamId;
    if (streamId == null) {
      throw StateError('No active SAF write stream to finalize.');
    }
    final finalUri = await _channel
        .invokeMethod<String>('finalizeWrite', <String, dynamic>{
          'streamId': streamId,
          'mimeType': mimeType,
          'conflictPolicy': conflictPolicy.name,
        });
    _streamId = null;
    _finalized = true;
    return finalUri ?? treeUri;
  }

  @override
  Future<void> abort() async {
    if (_finalized) return;
    final streamId = _streamId;
    _streamId = null;
    if (streamId == null) return;
    try {
      await _channel.invokeMethod<bool>('abortWrite', <String, dynamic>{
        'streamId': streamId,
      });
    } catch (_) {
      // Ignore cleanup errors.
    }
  }
}

class TransferCancelledException implements Exception {
  const TransferCancelledException();

  @override
  String toString() => 'Transfer was cancelled.';
}
