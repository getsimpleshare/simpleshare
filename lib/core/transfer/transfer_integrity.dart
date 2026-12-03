import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/transfer/windows_bcrypt_sha256.dart';

/// Incremental streaming SHA-256 calculator that uses constant memory (`O(1)`)
/// regardless of file size. Uses Windows hardware-accelerated CNG (`bcrypt.dll`)
/// when available and falls back cleanly to `package:crypto`.
class StreamingSha256Sink {
  StreamingSha256Sink() {
    _nativeContext = WindowsBcryptSha256Context.tryCreate();
    if (_nativeContext == null) {
      _digestSink = _DigestAccumulator();
      _inputSink = sha256.startChunkedConversion(_digestSink);
    }
  }

  WindowsBcryptSha256Context? _nativeContext;
  late final _DigestAccumulator _digestSink;
  late final ByteConversionSink _inputSink;
  bool _closed = false;
  String? _cachedHex;

  bool get isHardwareAccelerated => _nativeContext != null;

  void add(List<int> chunk) {
    if (_closed || chunk.isEmpty) return;
    final native = _nativeContext;
    if (native != null) {
      native.add(chunk);
    } else {
      _inputSink.add(chunk);
    }
  }

  String close() {
    if (_closed) return _cachedHex ?? '';
    _closed = true;
    final native = _nativeContext;
    if (native != null) {
      _cachedHex = native.finishHex();
      return _cachedHex!;
    }
    _inputSink.close();
    _cachedHex = _digestSink.digest.toString();
    return _cachedHex!;
  }

  /// Releases resources immediately when a stream aborts before completion.
  void discard() {
    if (_closed) return;
    _closed = true;
    _nativeContext?.discard();
    _nativeContext = null;
  }
}

class _DigestAccumulator implements Sink<Digest> {
  Digest? _digest;

  Digest get digest => _digest!;

  @override
  void add(Digest data) {
    _digest = data;
  }

  @override
  void close() {}
}

/// Computes SHA-256 hex digest over any byte [Stream] or [File] without
/// buffering the entire file in memory.
class TransferIntegrity {
  const TransferIntegrity._();

  static Future<String> computeSha256(Stream<List<int>> stream) async {
    final sink = StreamingSha256Sink();
    await for (final chunk in stream) {
      if (chunk.isNotEmpty) {
        sink.add(chunk);
      }
    }
    return sink.close();
  }

  static Future<String> computeFileSha256(
    File file, {
    int chunkSize = NetworkConstants.defaultStreamChunkBytes,
  }) async {
    final raf = await file.open(mode: FileMode.read);
    final sink = StreamingSha256Sink();
    final buffer = List<int>.filled(chunkSize, 0);
    try {
      while (true) {
        final read = await raf.readInto(buffer);
        if (read <= 0) break;
        sink.add(read == chunkSize ? buffer : buffer.sublist(0, read));
      }
      return sink.close();
    } finally {
      await raf.close();
    }
  }
}
