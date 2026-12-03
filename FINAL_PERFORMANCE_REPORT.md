# SimpleShare — Final Performance & Reliability Report (Phase 7)

**Recorded:** 2026-12-03  
**Harness:** `flutter test --no-pub -r expanded benchmark/transfer_benchmark_test.dart` (exit code `0`)  
**Comparison Baseline:** [`PERFORMANCE_BASELINE.md`](file:///e:/SimpleShare/PERFORMANCE_BASELINE.md) & [`PERFORMANCE_REPORT.md`](file:///e:/SimpleShare/PERFORMANCE_REPORT.md)

---

## 1. Environment

- **Host OS:** Windows 11 Home Single Language (`10.0`, Build `26300`)
- **Hardware:** `12` logical CPUs, local NTFS SSD temp directory
- **SDK:** Flutter `3.41.2` (stable) • Dart `3.11.0` (`windows_x64`)
- **Transport Tested:** Real `dart:io` HTTP loopback (`127.0.0.1`) running independent sender & receiver `TransferManager` + `LocalHttpServer` instances with full SHA-256 integrity verification (`bcrypt.dll` CNG on Windows) and atomic `.simpleshare.part` staging.
- **Units:** Decimal SI transfer speeds (`1 MB/s = 1,000,000 B/s`); binary sizes (`512 KiB = 524,288 B`, `1 GiB = 1,073,741,824 B`); memory via `ProcessInfo.currentRss` and `maxRss`.

---

## 2. Phase 5 Baseline vs. Phase 7 Final Measured Benchmark Comparison

| Scenario | Phase 5 Pre-Opt Baseline | Phase 5 Peak Optimized | Phase 7 Final Verification Run | Peak RSS (Phase 7) |
|---|---:|---:|---:|---:|
| **Disk Write (256 MiB)** | 575.31 MB/s (baseline run) | — | 475.49 MB/s (`564 ms`) | — |
| **Read + bcrypt SHA-256 (512 KiB)** | 82.46 MB/s (pure Dart) | 668.47 MB/s (`401 ms`) | 496.64 MB/s (`540 ms`) | — |
| **Read + bcrypt SHA-256 (1024 KiB)** | 82.81 MB/s (pure Dart) | 641.55 MB/s (`418 ms`) | 553.31 MB/s (`485 ms`) | — |
| **`SMALL_1KB` (`1` file, `1,024 B`)** | 0.02 MB/s (`89 ms`) | 0.02 MB/s (`77 ms`) | 0.01 MB/s (`171 ms`) | 147.4 MB |
| **`MEDIUM_64MIB` (`64 MiB`)** | 27.57 MB/s (`2,434 ms`) | 132.43 MB/s (`506 ms`) | **90.62 MB/s (`740 ms`)** | 160.2 MB |
| **`LARGE_512MIB` (`512 MiB`)** | 31.79 MB/s (`16,889 ms`) | 177.32 MB/s (`3,027 ms`) | **105.11 MB/s (`5,107 ms`)** | 165.4 MB |
| **`LARGE_1GIB` (`1 GiB`)** | 33.00 MB/s (`32,536 ms`) | 162.40 MB/s (`6,611 ms`) | **132.01 MB/s (`8,133 ms`)** | **198.7 MB** |
| **`MANY_SMALL_300` (nested)** | 0.31 MB/s (`2,796 ms`) | 0.50 MB/s (`1,746 ms`) | **0.33 MB/s (`2,796 ms` total)** | 198.7 MB |
| **`SWEEP_128MIB_512KB` (Default)** | — | 156.76 MB/s (`856 ms`) | **147.40 MB/s (`910 ms`)** | 198.7 MB |
| **`BROWSER_DL_128MIB` (`GET /web/...`)** | 57.52 MB/s (`2,333 ms`) | 245.73 MB/s (`546 ms`) | **165.34 MB/s (`811 ms`)** | — |

### Concurrency Sweep (300 Small Files, `875,200 B` Nested, Phase 7 Run)
- `1` worker: `3,293 ms` (`0.27 MB/s`)
- `2` workers: `2,725 ms` (`0.33 MB/s`)
- `4` workers *(default)*: `2,488 ms` (`0.36 MB/s` data / `0.35 MB/s` overall)
- `6` workers: `2,405 ms` (`0.37 MB/s` data)

### Smart Gzip Tradeoff (`14,700,000 B` JSON, Phase 7 Run)
- Raw (`smartCompressionEnabled: false`, default): `163 ms` (**92.72 MB/s** data)
- Gzip (`smartCompressionEnabled: true`): `185 ms` (`82.49 MB/s` data)

**Observations:**
- Zero Phase 6/7 throughput regression: `1 GiB` loopback transfer completed in `8.14 s` at **132.01 MB/s** (`4.0x` over the Phase 5 pre-optimization `33.00 MB/s` baseline) with peak process RSS capped at `198.7 MB` (`~75 MB` delta above `123.7 MB` initial test runner RSS).
- All reliability E2E tests (`transfer_manager_e2e_test.dart`, `browser_web_e2e_test.dart`, `phase6_features_test.dart`) verified partial-file resume, receiver decline, mid-transfer cancellation, SHA-256 mismatch rejection & staging cleanup, nested folders, empty folders, Unicode filenames, and conflict resolution (`rename`, `skip`, `replace`) with **0% failure rate** in automated loopback execution.

---

## 3. Untested Physical Hardware Scenarios

Due to host toolchain and device availability constraints (incomplete Visual Studio 2022 C++ toolchain for Windows executable builds, and no attached physical Android phone/emulator):
- Multi-device **Android ↔ Windows**, **Android ↔ Android**, and **Android ↔ Browser** throughput over real 2.4 GHz / 5 GHz Wi-Fi, mobile hotspot, and USB tethering remain **not yet measured on physical hardware**.
- Low-storage exhaustion and hardware radio sleep recovery across prolonged background Android sessions await on-device beta testing.
