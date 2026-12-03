# File & Text Transfer Engine Lifecycle

Implemented across [`lib/core/transfer/`](file:///e:/SimpleShare/lib/core/transfer) and [`lib/core/files/`](file:///e:/SimpleShare/lib/core/files).

## 1. Native File Transfer State Machine

1. **Offer (`POST /api/v1/transfers/offer`):** Sender posts manifest entries (`<= 50,000` files, JSON `<= 10 MiB`), receiving a `transferId` and scoped `offerSecret`.
2. **Receiver Approval (`IncomingTransferListener`):**
   - Displays sender identity, file summary, conflicts warning, and selectable `FileConflictPolicy` (`rename`, `skip`, `replace` — defaulting safely to `rename`).
   - Only after explicit Accept does the receiver mint an `uploadToken` (`24` bytes `Random.secure()`, `2 h` TTL). Optional fast-accept stays disabled by default (`requireConfirmation = true`, `fastAcceptEnabled = false`).
3. **Bounded Parallel Streaming (`TransferQueue` & `TransferHttpClient`):**
   - Default `4` concurrent workers (`TransferSettings`), adaptive pressure backoff on errors.
   - Sender reads via `LocalFileSource` / `AndroidSafFileSource` in `512 KiB` configurable chunks (`256 KiB` / `512 KiB` / `1 MiB`).
   - Uploads stream over persistent HTTP keep-alive pools (`maxConnectionsPerHost = 8`) using `addStream(...)` to honor TCP backpressure in `O(chunk)` RAM.
   - Optional user-enabled `SmartCompressionPolicy` negotiates `X-SimpleShare-Encoding: gzip` strictly for eligible text/JSON/code/SVG payloads (`4 KB – 64 MiB`).
4. **Staging, Resume & Integrity:**
   - Receiver coalesces chunks (`512 KiB` write batching) into `.simpleshare.part` staging files (`LocalFileDestination` / `AndroidSafFileDestination`).
   - Interruption recovery checks existing partial offsets (`POST /api/v1/transfers/{id}/resume`); Windows hashes partial bytes incrementally while Android `SafFileBridge.kt` hashes `[0..offset)` prefix bytes natively via `MessageDigest` before opening `"wa"` append mode.
   - SHA-256 verification (via Windows CNG `bcrypt.dll` on Windows, `MessageDigest` / `package:crypto` fallback elsewhere) precedes atomic promotion; mismatch returns `422` and deletes the staging file immediately.
5. **Metrics & Wake Lock:** `SpeedTracker` computes decimal SI speeds (`current`, `average`, `peak`) and ETA (`>= 1 s` and `>= 128 KiB`), throttling UI updates to `100 ms` and Android foreground notifications to `400 ms`, while `ScreenWakeLockManager` keeps the display awake during active transfers.

## 2. Offline Text & Link Sharing (`TextShareManager`)

- Enforces `SafeTextShareInspector.maxUtf8Bytes = 65536` (`16,384` chars) and rejects dangerous schemes (`javascript:`, `data:`).
- Clipboard contents are read strictly on explicit user tap (`SendScreen`).
- Incoming text offers open an explicit modal (`IncomingTextListener`) before copying or saving.
