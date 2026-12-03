# SimpleShare — Performance Report (Phase 5)

**Recorded:** 2026-12-03  
**Harness:** `benchmark/transfer_benchmark_test.dart` (`flutter test --no-pub -r expanded benchmark/transfer_benchmark_test.dart`, exit code `0`)  
**Baseline Comparison Reference:** `PERFORMANCE_BASELINE.md`

---

## 1. Environment & Methodology

- **Hardware / CPU:** Intel x64 (`Intel64 Family 6 Model 154 Stepping 4`, 12 logical processors)
- **Operating System:** Microsoft Windows 11 Home Single Language (`10.0`, Build `26300`)
- **Runtime:** Flutter `3.41.2` (stable) • Dart `3.11.0` (`windows_x64`)
- **Storage:** Local NTFS drive (`C:\Users\...\AppData\Local\Temp`)
- **Network Scope:** Same-host IPv4 loopback (`127.0.0.1`) running independent `TransferManager` + `LocalHttpServer` instances for sender, receiver, and browser download streaming.
- **Unit Convention:**
  - Network transfer speeds (`dataSpeed`, `overallSpeed`, `Formatters.formatSpeed`, and SimpleShare Web) use **decimal SI units** (`1 KB/s = 1,000 B/s`, `1 MB/s = 1,000,000 B/s`, `1 GB/s = 1,000,000,000 B/s`).
  - Binary data sizes (`KiB`, `MiB`, `GiB`) denote powers of `1024` (`512 KiB = 524,288 B`, `1 GiB = 1,073,741,824 B`).
  - Process memory is reported using `ProcessInfo.currentRss` and `ProcessInfo.maxRss`.

---

## 2. Before vs. After Benchmark Comparison (Measured)

### A. Disk I/O, Hashing & Directory Enumeration (256 MiB / 1,000 Files)

| Metric | Baseline (Before) | Phase 5 (After) | Improvement |
|---|---:|---:|---:|
| Read + SHA-256 (64 KB chunks) | 3,931 ms (68.28 MB/s) | 666 ms (403.03 MB/s) | **5.90x** |
| Read + SHA-256 (256 KB chunks) | 3,535 ms (75.92 MB/s) | 461 ms (581.10 MB/s) | **7.65x** |
| Read + SHA-256 (512 KB chunks) | 3,255 ms (82.46 MB/s) | **401 ms (668.47 MB/s)** | **8.11x** |
| Read + SHA-256 (1024 KB chunks) | 3,241 ms (82.81 MB/s) | 418 ms (641.55 MB/s) | **7.75x** |
| Stream Hash (`File.openRead`, 256 MiB) | 3,350 ms (80.11 MB/s) | 499 ms (537.61 MB/s) | **6.71x** |
| Manifest Enumeration (`1,000` files / `21` dirs) | 390 ms (2,559 files/s) | **298 ms (3,356 files/s)** | **1.31x** |

### B. End-to-End Transfer Scenarios (`127.0.0.1` Loopback)

| Scenario | Files | Total Bytes | Baseline Speed (Time) | Optimized Speed (Time) | Speedup | Peak RSS |
|---|---:|---:|---:|---:|---:|---:|
| `SMALL_1KB` | 1 | 1,024 B | 0.02 MB/s (data 61 ms / total 89 ms) | 0.02 MB/s (data 43 ms / total 77 ms) | **1.30x** data | 156.3 MB |
| `MEDIUM_64MIB` | 1 | 67,108,864 B | 27.57 MB/s (2,434 ms) | **132.43 MB/s (506 ms)** | **4.80x** | 158.3 MB |
| `LARGE_512MIB` | 1 | 536,870,912 B | 31.79 MB/s (16,889 ms) | **177.32 MB/s (3,027 ms)** | **5.58x** | 164.6 MB |
| `LARGE_1GIB` | 1 | 1,073,741,824 B | 33.00 MB/s (32,536 ms) | **162.40 MB/s (6,611 ms)** | **4.92x** | 197.9 MB |
| `MANY_SMALL_300` (nested) | 300 | 875,200 B | 0.31 MB/s (2,796 ms) | **0.50 MB/s (1,746 ms)** | **1.60x** | 197.9 MB |
| `BROWSER_DL_128MIB` (`GET /web/...`) | 1 | 134,217,728 B | 57.52 MB/s (2,333 ms) | **245.73 MB/s (546 ms)** | **4.27x** | — |

---

## 3. Parameter Sweep Results (Measured)

### A. Stream & Write Buffer Size Sweep (`128 MiB` File, `1` File E2E)

| Buffer / Chunk Size | Data Duration | Data Throughput | Overall Throughput | RSS Delta |
|---|---:|---:|---:|---:|
| `256 KiB` | 1,076 ms | 124.71 MB/s | 123.43 MB/s | 158.0 → 163.1 MB |
| `512 KiB` *(Default)* | 856 ms | 156.76 MB/s | 155.54 MB/s | 163.1 → 151.6 MB |
| `1024 KiB` (`1 MiB`) | 789 ms | 169.97 MB/s | 168.62 MB/s | 151.6 → 162.2 MB |

*Decision:* `512 KiB` (`524,288 B`) is selected as the default to deliver near-peak throughput while capping per-worker RAM overhead at `512 KiB` on memory-constrained mobile devices; `1 MiB` is selectable under **Settings → Advanced Performance Tuning**.

### B. Bounded Concurrency Sweep (`300` Small Files, `875,200 B` Nested Folders)

| Concurrent Workers | Data Duration | Throughput | Setup Overhead |
|---|---:|---:|---:|
| `1` | 2,225 ms | 0.39 MB/s | 64 ms |
| `2` | 1,776 ms | 0.49 MB/s | 41 ms |
| `4` *(Default)* | **1,533 ms** | **0.57 MB/s** | 36 ms |
| `6` | 1,462 ms | 0.60 MB/s | 43 ms |

*Decision:* Defaulting to `4` workers yields **+46%** speedup over single-stream (`1` worker) without overloading file descriptors or Android SAF channels (`6` workers gave only +5% additional speedup for +50% socket/handle contention).

### C. Smart Text Compression Tradeoff (`14.7 MB` / `14,700,000 B` JSON Payload)

| Mode | Data Duration | Effective Throughput |
|---|---:|---:|
| Uncompressed (`smartCompressionEnabled: false`, Default) | **88 ms** | **165.85 MB/s** |
| Gzip (`smartCompressionEnabled: true`) | 128 ms | 114.20 MB/s |

*Decision:* On fast LAN/loopback links (>100 MB/s), raw streaming outperforms gzip due to gzip CPU cost. Therefore, `smartCompressionEnabled` defaults to `false` for maximum local speed and can be toggled ON by users on slower 2.4 GHz Wi-Fi or hotspots for eligible text/JSON/code files (`4 KB – 64 MiB`). Binary/media/archive formats are always skipped.

---

## 4. Untested Cross-Device Hardware Combinations

Due to host toolchain and device availability constraints (incomplete Visual Studio 2022 C++ toolchain for Windows executable builds, unaccepted Android SDK licenses, and no attached physical Android device or emulator), the following combinations were **not executed on physical multi-device hardware** in this environment:
- Android → Android (Wi-Fi / hotspot / USB tethering)
- Android → Windows (Wi-Fi / hotspot / USB tethering)
- Windows → Windows across physical Ethernet / Wi-Fi NICs
- Android device ↔ desktop Chrome/Edge over Wi-Fi/hotspot
- Windows device ↔ Android Chrome over Wi-Fi/hotspot
- Multi-gigabyte (`5 GB` / `10 GB`) transfers (deferred to physical storage tests; `1 GiB` verified in loopback harness with `O(chunk)` bounded RSS)

No speeds for those unexecuted hardware scenarios have been fabricated or extrapolated.
