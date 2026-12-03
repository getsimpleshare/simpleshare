import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

typedef _GetProcessHeapNative = Pointer<Void> Function();
typedef _GetProcessHeapDart = Pointer<Void> Function();

typedef _HeapAllocNative =
    Pointer<Uint8> Function(Pointer<Void>, Uint32, IntPtr);
typedef _HeapAllocDart = Pointer<Uint8> Function(Pointer<Void>, int, int);

typedef _HeapFreeNative = Int32 Function(Pointer<Void>, Uint32, Pointer<Void>);
typedef _HeapFreeDart = int Function(Pointer<Void>, int, Pointer<Void>);

typedef _BCryptOpenAlgNative =
    Int32 Function(
      Pointer<Pointer<Void>>,
      Pointer<Uint16>,
      Pointer<Uint16>,
      Uint32,
    );
typedef _BCryptOpenAlgDart =
    int Function(Pointer<Pointer<Void>>, Pointer<Uint16>, Pointer<Uint16>, int);

typedef _BCryptGetPropNative =
    Int32 Function(
      Pointer<Void>,
      Pointer<Uint16>,
      Pointer<Uint8>,
      Uint32,
      Pointer<Uint32>,
      Uint32,
    );
typedef _BCryptGetPropDart =
    int Function(
      Pointer<Void>,
      Pointer<Uint16>,
      Pointer<Uint8>,
      int,
      Pointer<Uint32>,
      int,
    );

typedef _BCryptCreateHashNative =
    Int32 Function(
      Pointer<Void>,
      Pointer<Pointer<Void>>,
      Pointer<Uint8>,
      Uint32,
      Pointer<Uint8>,
      Uint32,
      Uint32,
    );
typedef _BCryptCreateHashDart =
    int Function(
      Pointer<Void>,
      Pointer<Pointer<Void>>,
      Pointer<Uint8>,
      int,
      Pointer<Uint8>,
      int,
      int,
    );

typedef _BCryptHashDataNative =
    Int32 Function(Pointer<Void>, Pointer<Uint8>, Uint32, Uint32);
typedef _BCryptHashDataDart =
    int Function(Pointer<Void>, Pointer<Uint8>, int, int);

typedef _BCryptFinishHashNative =
    Int32 Function(Pointer<Void>, Pointer<Uint8>, Uint32, Uint32);
typedef _BCryptFinishHashDart =
    int Function(Pointer<Void>, Pointer<Uint8>, int, int);

typedef _BCryptDestroyHashNative = Int32 Function(Pointer<Void>);
typedef _BCryptDestroyHashDart = int Function(Pointer<Void>);

class _NativeSha256CleanupToken {
  _NativeSha256CleanupToken(this.engine)
    : hashHandlePtr = engine
          .alloc(sizeOf<Pointer<Void>>())
          .cast<Pointer<Void>>(),
      hashObjectPtr = engine.alloc(engine.objectLength);

  final WindowsBcryptEngine engine;
  Pointer<Pointer<Void>> hashHandlePtr;
  Pointer<Uint8> hashObjectPtr;
  Pointer<Uint8> scratchPtr = nullptr;
  int scratchCapacity = 0;
  bool disposed = false;

  Pointer<Uint8> ensureScratch(int requiredBytes) {
    if (scratchCapacity >= requiredBytes && scratchPtr != nullptr) {
      return scratchPtr;
    }
    if (scratchPtr != nullptr) {
      engine.free(scratchPtr);
      scratchPtr = nullptr;
      scratchCapacity = 0;
    }
    scratchPtr = engine.alloc(requiredBytes);
    scratchCapacity = requiredBytes;
    return scratchPtr;
  }

  void dispose() {
    if (disposed) return;
    disposed = true;
    final hHash = hashHandlePtr.value;
    if (hHash != nullptr) {
      engine.destroyHashHandle(hHash);
      hashHandlePtr.value = nullptr;
    }
    engine.free(hashHandlePtr.cast<Uint8>());
    engine.free(hashObjectPtr);
    if (scratchPtr != nullptr) {
      engine.free(scratchPtr);
      scratchPtr = nullptr;
      scratchCapacity = 0;
    }
  }
}

/// Process-wide Windows CNG (`bcrypt.dll`) SHA-256 engine leveraging hardware
/// SHA-NI / AVX acceleration when running on Windows. Returns `null` if
/// unavailable on the host OS.
class WindowsBcryptEngine {
  WindowsBcryptEngine._({
    required this.processHeap,
    required _HeapAllocDart heapAlloc,
    required _HeapFreeDart heapFree,
    required this.algHandle,
    required this.objectLength,
    required _BCryptCreateHashDart createHash,
    required _BCryptHashDataDart hashData,
    required _BCryptFinishHashDart finishHash,
    required _BCryptDestroyHashDart destroyHash,
  }) : _heapAlloc = heapAlloc,
       _heapFree = heapFree,
       _createHash = createHash,
       _hashData = hashData,
       _finishHash = finishHash,
       _destroyHash = destroyHash;

  static final WindowsBcryptEngine? instance = _tryInit();

  final Pointer<Void> processHeap;
  final _HeapAllocDart _heapAlloc;
  final _HeapFreeDart _heapFree;
  final Pointer<Void> algHandle;
  final int objectLength;
  final _BCryptCreateHashDart _createHash;
  final _BCryptHashDataDart _hashData;
  final _BCryptFinishHashDart _finishHash;
  final _BCryptDestroyHashDart _destroyHash;

  static WindowsBcryptEngine? _tryInit() {
    if (!Platform.isWindows) return null;
    try {
      final kernel32 = DynamicLibrary.open('kernel32.dll');
      final bcrypt = DynamicLibrary.open('bcrypt.dll');

      final getProcessHeap = kernel32
          .lookupFunction<_GetProcessHeapNative, _GetProcessHeapDart>(
            'GetProcessHeap',
          );
      final heapAlloc = kernel32
          .lookupFunction<_HeapAllocNative, _HeapAllocDart>('HeapAlloc');
      final heapFree = kernel32.lookupFunction<_HeapFreeNative, _HeapFreeDart>(
        'HeapFree',
      );

      final openAlg = bcrypt
          .lookupFunction<_BCryptOpenAlgNative, _BCryptOpenAlgDart>(
            'BCryptOpenAlgorithmProvider',
          );
      final getProp = bcrypt
          .lookupFunction<_BCryptGetPropNative, _BCryptGetPropDart>(
            'BCryptGetProperty',
          );
      final createHash = bcrypt
          .lookupFunction<_BCryptCreateHashNative, _BCryptCreateHashDart>(
            'BCryptCreateHash',
          );
      final hashData = bcrypt
          .lookupFunction<_BCryptHashDataNative, _BCryptHashDataDart>(
            'BCryptHashData',
          );
      final finishHash = bcrypt
          .lookupFunction<_BCryptFinishHashNative, _BCryptFinishHashDart>(
            'BCryptFinishHash',
          );
      final destroyHash = bcrypt
          .lookupFunction<_BCryptDestroyHashNative, _BCryptDestroyHashDart>(
            'BCryptDestroyHash',
          );

      final heap = getProcessHeap();
      if (heap == nullptr) return null;

      Pointer<Uint16> allocUtf16(String value) {
        final units = value.codeUnits;
        final ptr = heapAlloc(
          heap,
          0x00000008,
          (units.length + 1) * 2,
        ).cast<Uint16>();
        final view = ptr.asTypedList(units.length + 1);
        for (var i = 0; i < units.length; i++) {
          view[i] = units[i];
        }
        view[units.length] = 0;
        return ptr;
      }

      final algIdPtr = allocUtf16('SHA256');
      final propNamePtr = allocUtf16('ObjectLength');
      final algOutPtr = heapAlloc(
        heap,
        0x00000008,
        sizeOf<Pointer<Void>>(),
      ).cast<Pointer<Void>>();
      final objLenOut = heapAlloc(heap, 0x00000008, 4).cast<Uint32>();
      final cbResOut = heapAlloc(heap, 0x00000008, 4).cast<Uint32>();

      try {
        final status = openAlg(algOutPtr, algIdPtr, nullptr, 0);
        if (status < 0 || algOutPtr.value == nullptr) return null;
        final algHandle = algOutPtr.value;

        final propStatus = getProp(
          algHandle,
          propNamePtr,
          objLenOut.cast<Uint8>(),
          4,
          cbResOut,
          0,
        );
        if (propStatus < 0 || objLenOut.value <= 0) return null;

        return WindowsBcryptEngine._(
          processHeap: heap,
          heapAlloc: heapAlloc,
          heapFree: heapFree,
          algHandle: algHandle,
          objectLength: objLenOut.value,
          createHash: createHash,
          hashData: hashData,
          finishHash: finishHash,
          destroyHash: destroyHash,
        );
      } finally {
        heapFree(heap, 0, algIdPtr.cast<Void>());
        heapFree(heap, 0, propNamePtr.cast<Void>());
        heapFree(heap, 0, algOutPtr.cast<Void>());
        heapFree(heap, 0, objLenOut.cast<Void>());
        heapFree(heap, 0, cbResOut.cast<Void>());
      }
    } catch (_) {
      return null;
    }
  }

  Pointer<Uint8> alloc(int bytes) => _heapAlloc(processHeap, 0, bytes);

  void free(Pointer<Uint8> ptr) {
    if (ptr != nullptr) {
      _heapFree(processHeap, 0, ptr.cast<Void>());
    }
  }

  void destroyHashHandle(Pointer<Void> hHash) {
    _destroyHash(hHash);
  }
}

/// Native incremental SHA-256 context backed by Windows `bcrypt.dll`.
class WindowsBcryptSha256Context {
  WindowsBcryptSha256Context._(this._token);

  static final Finalizer<_NativeSha256CleanupToken> _finalizer =
      Finalizer<_NativeSha256CleanupToken>((token) => token.dispose());

  final _NativeSha256CleanupToken _token;
  bool _closed = false;

  static WindowsBcryptSha256Context? tryCreate() {
    final engine = WindowsBcryptEngine.instance;
    if (engine == null) return null;

    final token = _NativeSha256CleanupToken(engine);
    token.hashHandlePtr.value = nullptr;
    final status = engine._createHash(
      engine.algHandle,
      token.hashHandlePtr,
      token.hashObjectPtr,
      engine.objectLength,
      nullptr,
      0,
      0,
    );
    if (status < 0 || token.hashHandlePtr.value == nullptr) {
      token.dispose();
      return null;
    }
    final ctx = WindowsBcryptSha256Context._(token);
    _finalizer.attach(ctx, token, detach: ctx);
    return ctx;
  }

  void add(List<int> chunk) {
    if (_closed || chunk.isEmpty) return;
    final hHash = _token.hashHandlePtr.value;
    if (hHash == nullptr) return;

    final len = chunk.length;
    final buf = _token.ensureScratch(len);
    buf.asTypedList(len).setAll(0, chunk);
    final status = _token.engine._hashData(hHash, buf, len, 0);
    if (status < 0) {
      throw StateError('BCryptHashData failed with status $status');
    }
  }

  String finishHex() {
    if (_closed) {
      throw StateError('WindowsBcryptSha256Context already finished.');
    }
    _closed = true;
    final hHash = _token.hashHandlePtr.value;
    final outBuf = _token.ensureScratch(32);
    try {
      final status = _token.engine._finishHash(hHash, outBuf, 32, 0);
      if (status < 0) {
        throw StateError('BCryptFinishHash failed with status $status');
      }
      final digest = Uint8List.fromList(outBuf.asTypedList(32));
      final sb = StringBuffer();
      for (final b in digest) {
        sb.write(b.toRadixString(16).padLeft(2, '0'));
      }
      return sb.toString();
    } finally {
      _finalizer.detach(this);
      _token.dispose();
    }
  }

  void discard() {
    if (_closed) return;
    _closed = true;
    _finalizer.detach(this);
    _token.dispose();
  }
}
