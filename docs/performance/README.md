# Performance Benchmark Methodology & Results

Harness: [`benchmark/transfer_benchmark_test.dart`](file:///e:/SimpleShare/benchmark/transfer_benchmark_test.dart)

## 1. Methodology

- Spawns independent sender and receiver `TransferManager` + `LocalHttpServer` instances bound to `127.0.0.1` inside Dart test harness on Windows 11 x64 (`12` logical CPUs, NTFS SSD).
- Tests real HTTP chunk streaming, SHA-256 verification, `.simpleshare.part` staging + atomic rename, and Browser Web download paths end-to-end.
- Measures wall-clock setup & data durations, decimal SI throughput (`1 MB/s = 1,000,000 B/s`), and `ProcessInfo.currentRss` / `maxRss`.

## 2. Summary of Measured Loopback Milestones

| Scenario | Phase 5 Baseline | Phase 5 Peak Optimized | Phase 7 Final Run |
|---|---:|---:|---:|
| `MEDIUM_64MIB` (`64 MiB`) | 27.57 MB/s | 132.43 MB/s | 90.62 MB/s |
| `LARGE_512MIB` (`512 MiB`) | 31.79 MB/s | 177.32 MB/s | 105.11 MB/s |
| `LARGE_1GIB` (`1 GiB`) | 33.00 MB/s | 162.40 MB/s | 132.01 MB/s (`maxRss` 198.7 MB) |
| `BROWSER_DL_128MIB` | 57.52 MB/s | 245.73 MB/s | 165.34 MB/s |

Full breakdown & sweeps (chunk size `256/512/1024 KiB`, concurrency `1/2/4/6`, raw vs gzip text): [`PERFORMANCE_REPORT.md`](file:///e:/SimpleShare/PERFORMANCE_REPORT.md) and [`FINAL_PERFORMANCE_REPORT.md`](file:///e:/SimpleShare/FINAL_PERFORMANCE_REPORT.md). Real Wi-Fi/hotspot/USB tethering multi-device hardware benchmarks remain pending physical Android device attachment.
