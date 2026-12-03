import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:simpleshare/core/constants/network_constants.dart';

/// Platform-agnostic readable source for a file in a transfer session.
abstract interface class FileSource {
  String get fileId;
  String get name;
  String get relativePath;
  int get size;
  String? get mimeType;
  DateTime? get lastModified;
  bool get isMedia;

  /// Opens a bounded, backpressure-aware byte stream starting at [offset].
  Future<Stream<List<int>>> openRead({
    int offset = 0,
    int chunkSize = NetworkConstants.defaultStreamChunkBytes,
  });

  /// Optional small thumbnail bytes for previewing photos/videos without
  /// reading large files into memory.
  Future<Uint8List?> loadThumbnail({int maxSize = 128});
}

/// Result returned by platform file/media/folder pickers.
@immutable
class PickSelectionResult {
  const PickSelectionResult({
    this.sources = const <FileSource>[],
    this.directoryPaths = const <String>[],
    this.skippedCount = 0,
    this.cancelled = false,
  });

  final List<FileSource> sources;
  final List<String> directoryPaths;
  final int skippedCount;
  final bool cancelled;

  bool get isEmpty => sources.isEmpty && directoryPaths.isEmpty;
}

/// Streaming [FileSource] backed by a standard `dart:io` [File] (Windows).
class LocalFileSource implements FileSource {
  LocalFileSource({
    required this.fileId,
    required this.file,
    required this.relativePath,
    required this.size,
    this.mimeType,
    this.lastModified,
  });

  @override
  final String fileId;

  final File file;

  @override
  final String relativePath;

  @override
  final int size;

  @override
  final String? mimeType;

  @override
  final DateTime? lastModified;

  @override
  String get name => relativePath.split('/').last;

  @override
  bool get isMedia {
    final lower = name.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif') ||
        lower.endsWith('.mp4') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.webm');
  }

  /// Exposes local path purely for lightweight UI image previews (`FileImage`)
  /// on desktop without ever reading full files into a byte array.
  String get localPath => file.path;

  @override
  Future<Stream<List<int>>> openRead({
    int offset = 0,
    int chunkSize = NetworkConstants.defaultStreamChunkBytes,
  }) async {
    if (!await file.exists()) {
      throw FileSystemException('Source file no longer exists.', file.path);
    }
    final currentSize = await file.length();
    if (offset < 0 || offset > currentSize) {
      throw RangeError.range(offset, 0, currentSize, 'offset');
    }
    final safeChunk = chunkSize.clamp(65536, 2 * 1024 * 1024);
    return _readFileChunked(file, offset, safeChunk);
  }

  Stream<List<int>> _readFileChunked(
    File targetFile,
    int offset,
    int chunkSize,
  ) async* {
    final raf = await targetFile.open(mode: FileMode.read);
    try {
      if (offset > 0) {
        await raf.setPosition(offset);
      }
      while (true) {
        final buffer = Uint8List(chunkSize);
        final read = await raf.readInto(buffer);
        if (read <= 0) break;
        if (read == chunkSize) {
          yield buffer;
        } else {
          yield Uint8List.sublistView(buffer, 0, read);
        }
      }
    } finally {
      await raf.close();
    }
  }

  @override
  Future<Uint8List?> loadThumbnail({int maxSize = 128}) async => null;
}

/// Streaming [FileSource] backed by an Android Storage Access Framework (SAF)
/// `content://` URI via [SafFileBridge]. Never reads entire files into RAM.
class AndroidSafFileSource implements FileSource {
  AndroidSafFileSource({
    required this.fileId,
    required this.uri,
    required this.name,
    required this.relativePath,
    required this.size,
    required MethodChannel channel,
    this.mimeType,
    this.lastModified,
  }) : _channel = channel;

  @override
  final String fileId;

  final String uri;

  @override
  final String name;

  @override
  final String relativePath;

  @override
  final int size;

  @override
  final String? mimeType;

  @override
  final DateTime? lastModified;

  final MethodChannel _channel;

  @override
  bool get isMedia {
    final mime = mimeType?.toLowerCase() ?? '';
    if (mime.startsWith('image/') || mime.startsWith('video/')) return true;
    final lower = name.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.mp4') ||
        lower.endsWith('.mov');
  }

  @override
  Future<Stream<List<int>>> openRead({
    int offset = 0,
    int chunkSize = NetworkConstants.defaultStreamChunkBytes,
  }) async {
    final safeChunk = chunkSize.clamp(65536, 1048576);
    final streamId = await _channel.invokeMethod<int>(
      'openRead',
      <String, dynamic>{'uri': uri, 'offset': offset},
    );
    if (streamId == null) {
      throw StateError('Failed to open Android SAF input stream.');
    }

    return _readSafChunks(streamId, safeChunk);
  }

  Stream<List<int>> _readSafChunks(int streamId, int chunkSize) async* {
    try {
      while (true) {
        final chunk = await _channel.invokeMethod<Uint8List>(
          'readChunk',
          <String, dynamic>{'streamId': streamId, 'maxBytes': chunkSize},
        );
        if (chunk == null || chunk.isEmpty) {
          break;
        }
        yield chunk;
      }
    } finally {
      try {
        await _channel.invokeMethod<bool>('closeRead', <String, dynamic>{
          'streamId': streamId,
        });
      } catch (_) {
        // Ignore close errors after stream completion or cancellation.
      }
    }
  }

  @override
  Future<Uint8List?> loadThumbnail({int maxSize = 128}) async {
    if (!isMedia) return null;
    try {
      return await _channel.invokeMethod<Uint8List>(
        'getThumbnail',
        <String, dynamic>{'uri': uri, 'maxSize': maxSize},
      );
    } catch (_) {
      return null;
    }
  }
}
