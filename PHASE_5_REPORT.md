# SimpleShare — Phase 5 Report (High-Speed Transfer Optimization, Reliability & Production Readiness)

**Phase:** Performance Optimization, Hardening & Production Readiness  
**Flutter SDK:** 3.41.2 (stable) • **Dart SDK:** 3.11.0  
**Tests:** `48/48` unit, widget, E2E, and live Chrome/Edge DOM tests passing (`flutter analyze` = 0 issues)

---

## 1. Initial Bottlenecks & Performance Audit

Before modifying the transfer engine, `benchmark/transfer_benchmark_test.dart` measured baseline throughput (`PERFORMANCE_BASELINE.md`) on the Windows workstation (`12` logical CPUs, Windows 11 Build `26300`, NTFS SSD):
- Pure disk read (`512 KB` chunks) measured **1,283.01 MB/s** and sequential write **575.31 MB/s**, yet end-to-end `1 GiB` loopback transfer ran at only **33.00 MB/s** (`32.54 s`).
- Root causes measured in code and benchmarks:
  1. **Single-threaded pure-Dart `package:crypto` SHA-256 (~80 MB/s)** saturating both sender and receiver on one isolate.
  2. **Per-chunk `await request.flush()` / `await response.flush()` stalls** (`TransferHttpClient.uploadFile` & `TransferManager.streamOutgoingFileForBrowser`).
  3. **No HTTP connection reuse** (`HttpClient` created and closed per file, penalizing `MANY_SMALL_300` to `2.80 s`).
  4. **Unbuffered small disk & MethodChannel writes** (`LocalFileDestination`, `AndroidSafFileDestination`) + per-tiny-file `FlushFileBuffers` barriers (`await raf.flush()`).
  5. **`O(files)` UI state list copies & unthrottled notification/event emissions** on every chunk (`TransferManager`).
  6. **Redundant `FileSystemEntity.type` syscalls** during folder enumeration (`WindowsFileSystemAdapter`).
  7. **Android SAF resume hashing bug** (`AndroidSafFileDestination.writeStream` only hashed `[offset..end)` when resuming).
  8. **IEC vs decimal speed units** (`Formatters.formatSpeed` used `1024` instead of decimal `1000`-based `KB/s`, `MB/s`, `GB/s`).

---

## 2. Optimizations Implemented

- **Hardware-Accelerated Incremental SHA-256 (`lib/core/transfer/windows_bcrypt_sha256.dart`, `transfer_integrity.dart`, `SafFileBridge.kt`)**:
  - Uses Windows CNG (`bcrypt.dll` SHA-NI/AVX2 via `dart:ffi`) on Windows (`8.1x` faster at `512 KB`: `82.46 → 668.47 MB/s`) with automatic seamless fallback to `package:crypto` and immediate `discard()` resource cleanup on abort.
  - Added native Kotlin `MessageDigest.getInstance("SHA-256")` tracking in `SafFileBridge.kt`, hashing `[0..appendOffset)` prefix bytes before opening `"wa"` append streams so Android SAF resume integrity verifies accurately.
- **Persistent HTTP Keep-Alive & Backpressure Streaming (`lib/core/transfer/transfer_http_client.dart`)**:
  - Reuses persistent `HttpClient` control and upload pools (`idleTimeout = 30 s`, `maxConnectionsPerHost = 8`).
  - Replaced per-chunk `flush()` loops with `request.addStream(...)` and `response.addStream(...)` to respect OS TCP backpressure with `O(chunk)` memory.
  - Added single-request inline SHA-256 verification (`X-SimpleShare-Sha256`) for small files (`<= 512 KiB`) with full fallback to `/verify` for older peers.
- **Buffered Coalesced Storage I/O & Enumeration (`file_source.dart`, `file_destination.dart`, `windows_file_system_adapter.dart`)**:
  - `LocalFileSource.openRead` reads `512 KiB` configurable `RandomAccessFile` chunks cleanly.
  - `LocalFileDestination` and `AndroidSafFileDestination` coalesce incoming packets into reusable `512 KiB` buffers before writing/crossing MethodChannel, eliminating redundant `exists()`/`FlushFileBuffers` stalls on small files while retaining `raf.flush()` on large/resumed writes.
  - `WindowsFileSystemAdapter` uses typed `Link`/`Directory`/`File` entities directly from `dir.list(followLinks: false)` (`+31%` enumeration speed) and cleans stale `.simpleshare.part` staging files older than `6 h`.
- **Adaptive Bounded Concurrency & Throttled Metrics (`transfer_queue.dart`, `speed_tracker.dart`, `transfer_manager.dart`)**:
  - Updated default file concurrency to `4` (verified via 1/2/4/6-worker sweep) with automatic pressure backoff on failures.
  - Replaced per-chunk list copying with `O(1)` in-place file progress updates, `100 ms` UI/WebSocket throttling, `400 ms` Android notification throttling, and rolling-window + EMA `SpeedTracker` (`current`, `average`, `peak` speed + meaningful ETA delayed until `>= 1 s` and `>= 128 KiB`).
- **Smart Optional Compression (`lib/core/transfer/compression_policy.dart`)**:
  - Negotiates `X-SimpleShare-Encoding: gzip` ONLY when enabled by user AND file is `4 KB – 64 MiB` of text/JSON/code/log/SVG/XML, skipping all images, videos, audio, archives, binaries, and PDFs; verified uncompressed SHA-256 on receipt.
- **Discovery, Browser & Security Hardening**:
  - `DiscoveryService` suppresses redundant `devicesStream` emissions on unchanging heartbeats; `LocalSessionNotifier` watches interface changes every `10 s` cleanly.
  - `assets/web/js/*`: Added `POST /api/v1/web/transfers/{id}/resume` upload offset recovery, event-loop yields during multi-GB hashing, coalesced `512 KiB` FS Access writes, `100 ms` throttled DOM row reuse, and decimal speed/ETA reporting.
  - `TransferPathValidator` now blocks `.simpleshare.part` staging-filename spoofing; Android manifest/R8 (`network_security_config.xml`, `proguard-rules.pro`, `key.properties` signing lookup) and Settings/ActiveTransfer UX upgraded cleanly.

---

## 3. Measured Summary (`127.0.0.1` Loopback)

Full metrics and sweeps are recorded in [`PERFORMANCE_REPORT.md`](file:///e:/SimpleShare/PERFORMANCE_REPORT.md):
- **`LARGE_512MIB`**: `31.79 MB/s (16,889 ms)` → **`177.32 MB/s (3,027 ms)`** (**5.58x** faster)
- **`LARGE_1GIB`**: `33.00 MB/s (32,536 ms)` → **`162.40 MB/s (6,611 ms)`** (**4.92x** faster, Peak RSS `197.9 MB`)
- **`MEDIUM_64MIB`**: `27.57 MB/s (2,434 ms)` → **`132.43 MB/s (506 ms)`** (**4.80x** faster)
- **`MANY_SMALL_300` (`4` workers)**: `0.31 MB/s (2,796 ms)` → **`0.57 MB/s (1,533 ms)`** (**1.82x** faster)
- **`BROWSER_DL_128MIB`**: `57.52 MB/s (2,333 ms)` → **`245.73 MB/s (546 ms)`** (**4.27x** faster)

---

## 4. Verification & Remaining Limitations

- `dart format .`: Passed (`113` files, `0` diffs)
- `flutter analyze --no-pub`: Passed (`No issues found!`)
- `flutter test --no-pub -r expanded`: **48/48 tests passed** (including `phase5_optimization_test.dart`, `browser_dom_smoke_test.dart` in Chrome `158` & Edge `158`, `transfer_manager_e2e_test.dart`, and `widget_test.dart`)
- **Host Toolchain Limits**:
  - Windows native `.exe` / MSIX builds remain blocked on this host because Visual Studio Build Tools 2022 `17.14.23` has an incomplete desktop C++ installation (`flutter doctor`).
  - Android release `.apk` / `.aab` builds and real Android ↔ Windows Wi-Fi/hotspot/USB tethering hardware tests remain pending acceptance of Android SDK licenses (`flutter doctor --android-licenses`) and physical Android device attachment.
