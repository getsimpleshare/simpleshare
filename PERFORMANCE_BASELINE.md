# SimpleShare — Performance Baseline (Pre-Phase 5)

**Recorded:** 2026-12-03  
**Harness:** `benchmark/transfer_benchmark_test.dart` (`flutter test --no-pub -r expanded benchmark/transfer_benchmark_test.dart`, exit code `0`)  
**Scope Note:** Loopback (`127.0.0.1`) host measurements running sender and receiver `TransferManager` + `LocalHttpServer` instances on the same Windows workstation. Android-to-Windows, Android-to-Android, and physical hardware Wi-Fi/hotspot tests could not be run on this host because Android SDK licenses are unaccepted and no physical Android device/emulator is attached.

---

## 1. Test Environment

- **Operating System:** Windows 11 Home Single Language (`10.0`, Build `26300`)
- **CPU:** Intel x64 (`Intel64 Family 6 Model 154 Stepping 4`, 12 logical processors)
- **Dart Runtime:** `3.11.0` (stable, `windows_x64`)
- **Storage:** NTFS local drive (`C:\Users\...\AppData\Local\Temp`)
- **Unit Convention:** Network throughput is reported in **decimal MB/s** (`1 MB/s = 1,000,000 bytes/sec`). Binary sizes (`MiB`, `GiB`) denote `1024^2` and `1024^3` bytes respectively. Memory RSS is measured via `ProcessInfo.currentRss` and `ProcessInfo.maxRss`.

---

## 2. Raw Disk & SHA-256 Micro-Benchmarks (256 MiB / 268,435,456 bytes)

| Operation | Chunk Size | Duration (ms) | Throughput (MB/s) |
|---|---:|---:|---:|
| Sequential disk write (`RandomAccessFile`) | 1024 KB | 466 ms | 575.31 MB/s |
| Sequential disk read | 64 KB | 662 ms | 405.22 MB/s |
| Sequential disk read | 256 KB | 266 ms | 1,005.47 MB/s |
| Sequential disk read | 512 KB | 209 ms | **1,283.01 MB/s** |
| Sequential disk read | 1024 KB | 258 ms | 1,040.08 MB/s |
| Disk read + `package:crypto` SHA-256 | 64 KB | 3,931 ms | 68.28 MB/s |
| Disk read + `package:crypto` SHA-256 | 256 KB | 3,535 ms | 75.92 MB/s |
| Disk read + `package:crypto` SHA-256 | 512 KB | 3,255 ms | 82.46 MB/s |
| Disk read + `package:crypto` SHA-256 | 1024 KB | 3,241 ms | 82.81 MB/s |
| Baseline `File.openRead()` + `TransferIntegrity.computeSha256` | 64 KB (Dart default) | 3,350 ms | 80.11 MB/s |

**Manifest & Directory Enumeration (`WindowsFileSystemAdapter.collectFromPaths`):**
- `1,000` files across `21` nested directories: **390 ms** (`2,559 files/s`).

---

## 3. Baseline End-to-End Transfer Results (`127.0.0.1` Loopback)

| Scenario | Files | Total Bytes | Setup (Offer+Accept) | Data Duration | Total Duration | Data Speed (MB/s) | Overall Speed (MB/s) | RSS Delta | Peak RSS |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `SMALL_1KB` | 1 | 1,024 B | 27 ms | 61 ms | 89 ms | 0.02 MB/s | 0.01 MB/s | 144.4 → 146.2 MB | 153.8 MB |
| `MEDIUM_64MIB` | 1 | 67,108,864 B | 5 ms | 2,434 ms | 2,439 ms | 27.57 MB/s | 27.51 MB/s | 149.4 → 148.2 MB | 156.8 MB |
| `LARGE_512MIB` | 1 | 536,870,912 B | 5 ms | 16,889 ms | 16,894 ms | 31.79 MB/s | 31.78 MB/s | 145.7 → 148.9 MB | 189.8 MB |
| `LARGE_1GIB` | 1 | 1,073,741,824 B | 10 ms | 32,536 ms | 32,546 ms | 33.00 MB/s | 32.99 MB/s | 157.0 → 170.2 MB | 189.8 MB |
| `MANY_SMALL_300` (nested) | 300 | 875,200 B | 65 ms | 2,796 ms | 2,862 ms | 0.31 MB/s | 0.31 MB/s | 148.9 → 155.9 MB | 189.8 MB |
| `BROWSER_DL_128MIB` (`GET /web/...`) | 1 | 134,217,728 B | — | 2,333 ms | 2,333 ms | 57.52 MB/s | 57.52 MB/s | — | — |

*(Note: Baseline end-to-end throughput for `1 GiB` is 33.00 MB/s even though disk read is 1,283 MB/s and disk write is 575 MB/s.)*

---

## 4. Measured Root Bottlenecks Identified in Code + Benchmarks

1. **Per-Chunk `await request.flush()` / `await response.flush()` (`TransferHttpClient.uploadFile` & `TransferManager.streamOutgoingFileForBrowser`)**:
   - Forces an async flush and socket push on every `64 KB` chunk read from `File.openRead()`, serializing disk read, socket write, and OS flush (~16,384 stalls per 1 GiB).
2. **Zero HTTP Connection Reuse (`TransferHttpClient`)**:
   - Allocates a new `HttpClient()` and closes it (`force: true`) on every single file (`PUT /files/{id}` + `POST /verify`), causing 300+ separate TCP handshakes/teardowns and dragging `MANY_SMALL_300` down to `2.86 s` (`0.31 MB/s`, ~105 files/s).
3. **Pure-Dart Single-Thread SHA-256 Bottleneck (`package:crypto` at ~80 MB/s)**:
   - Disk I/O reaches `1,283 MB/s` read and `575 MB/s` write, while `package:crypto` SHA-256 runs at ~`75–82 MB/s` synchronously on the main isolate. Running both sender and receiver hashing synchronously caps end-to-end single-process throughput near ~`33 MB/s` and blocks the UI isolate during large hashes.
4. **Small Unbuffered Disk Writes (`LocalFileDestination.writeStream` & `AndroidSafFileDestination`)**:
   - Calls `await raf.writeFrom(chunk)` (or `MethodChannel.invokeMethod('writeChunk', ...)`) on every raw HTTP stream packet instead of coalescing writes into bounded `256 KB–512 KB` buffers.
5. **Unthrottled `O(files)` Progress Snapshots (`TransferManager._updateOutgoingFile` / `_updateIncomingFile`)**:
   - On every chunk, copies the entire `List<TransferFileState>`, rebuilds & sorts `TransferManagerState` snapshots, writes SSE/WebSocket updates, and invokes Android foreground notification updates. On folders with hundreds or thousands of files, this adds heavy GC and UI-thread load.
6. **Extra Stat Calls During Directory Enumeration (`WindowsFileSystemAdapter._walkDirectory`)**:
   - Calls `FileSystemEntity.type(entity.path, followLinks: false)` per entity even when `dir.list(followLinks: false)` already returns typed `File` / `Directory` / `Link` instances, doubling filesystem metadata syscalls.
7. **Android SAF Resume Hashing Defect (`AndroidSafFileDestination.writeStream`)**:
   - Observed in code review (`lib/core/files/file_destination.dart`): when `offset > 0`, `AndroidSafFileDestination` initializes a fresh `StreamingSha256Sink()` starting at `offset` instead of hashing the full `[0..total)` file on resume, which would fail verification after resumption.
8. **Unit Convention Mismatch (`Formatters.formatSpeed`)**:
   - Currently divides speed by `1024` (IEC KiB/s / MiB/s) rather than decimal `1000`-based `KB/s` / `MB/s` / `GB/s`.
