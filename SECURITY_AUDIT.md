# SimpleShare — Security Audit Report (Phase 5)

**Audit Date:** 2026-12-03  
**Scope:** Native HTTP transfer protocol, UDP discovery, QR/manual pairing, browser-sharing (`SimpleShare Web`), filesystem path safety, Android manifest/SAF, and Windows filesystem boundaries.

---

## 1. Security Controls Verified

1. **Pairing Authentication & Replay Protection (`PairingSessionManager`, `ConnectionManager`)**
   - Cryptographically random secrets via `Random.secure()` (`PairingTokenGenerator`).
   - QR pairing `token` is single-use, time-bounded (`3 min` TTL), and bound to explicit receiver approval (`Accept` / `Decline`).
   - Manual pairing attempts and remote offers require explicit user consent; unsolicited incoming transfers are never auto-accepted.
   - Constant-time string comparisons (`PairingTokenGenerator.constantTimeEquals`) guard all secrets, bearer tokens, and pairing tokens.

2. **Scoped Transfer Tokens & Pre-Approval Enforcement (`TransferTokenManager`, `TransferManager`, `LocalHttpRouter`)**
   - Pending transfer offers receive a scoped `offerSecret` valid only for polling `/status` or cancelling.
   - Upload/download bearer tokens (`uploadToken`) are issued strictly **after** explicit user acceptance (`24`-byte `Random.secure()` tokens, `2 h` TTL) and revoked upon completion/cancellation/decline.
   - `/accept` and `/decline` endpoints reject non-loopback requests lacking authorization (`403 FORBIDDEN`).
   - Concurrent incoming transfers are capped (`maxConcurrentIncomingTransfers = 3`, returning `429 TOO_MANY_TRANSFERS`).

3. **Browser Sharing (`SimpleShare Web`) Isolation (`BrowserSecurityGuard`, `BrowserSessionManager`, `BrowserWebRouter`)**
   - QR URL embeds single-use `bootstrapToken` exchanged once for session credentials stored in `sessionStorage` and scrubbed from URL history via `history.replaceState`. Replays return `409 BOOTSTRAP_TOKEN_USED`.
   - Manual fallback uses a `6`-digit `accessCode` (`100000..999999`), revoked automatically on TTL expiry (`15/30/60 min`) or host Stop.
   - Simultaneous browser connections capped at `maxBrowserClients = 5` (`429 TOO_MANY_CLIENTS`).
   - **Host Header Validation** (`BrowserSecurityGuard.isValidHostHeader`): rejects spoofed `Host` headers (`403 INVALID_HOST`) against bound IPv4 addresses and `localhost` to mitigate DNS rebinding.
   - **Strict Origin Validation** (`BrowserSecurityGuard.isAllowedOrigin`): rejects cross-origin browser requests (`403 ORIGIN_NOT_ALLOWED`); wildcard `Access-Control-Allow-Origin: *` is never emitted.
   - **CSRF Protection**: state-changing `/api/v1/web/*` routes require `X-SimpleShare-CSRF` (`403 INVALID_CSRF_TOKEN`).
   - **Client Ownership Isolation**: `TransferManager.isOwnedByBrowserClient` prevents one connected browser client from accessing or acknowledging another client's transfers.
   - **Static Security Headers**: `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, `Cache-Control: no-store`.

4. **Path Traversal, Symlink & Staging File Safety (`TransferPathValidator`, `WindowsFileSystemAdapter`, `SafFileBridge.kt`)**
   - Rejects `..`, `.`, leading `/` or `\`, Windows drive prefixes (`C:`), null bytes, control characters, and unsafe Windows filename characters (`<>:"|?*`).
   - Rejects or prefixes Windows reserved DOS filenames (`CON`, `PRN`, `AUX`, `NUL`, `COM1–COM9`, `LPT1–LPT9`).
   - Asserts `p.isWithin(rootCanonical, joined)` before resolving any local write path.
   - Directory enumeration on Windows uses `followLinks: false` and explicitly skips OS symlinks/junctions (`entity is Link`).
   - **Phase 5 Hardening Fix:** `TransferPathValidator.isSafeRelativePath` now explicitly rejects incoming paths ending in `.simpleshare.part` so malicious senders cannot spoof or collide with active staging files.

5. **Request & Payload Limits + Cleanup (`LocalHttpRouter`, `LocalFileDestination`, `TransferManager`)**
   - JSON control/manifest requests are bounded to `10 MiB` (`_maxJsonBodyBytes`) on native routes and `5 MiB` (`_maxJsonBytes`) on browser routes; manifests are capped at `50,000` entries.
   - File upload streams strictly enforce `totalWritten + chunk.length <= expectedTotalSize` (`SIZE_MISMATCH` abort on overrun or under-run).
   - SHA-256 verification precedes `.simpleshare.part` → final file promotion on both sender and receiver; mismatches return `422 CHECKSUM_MISMATCH` and delete staging files immediately.
   - Stale `.simpleshare.part` staging files older than `6` hours are cleaned up on startup via `WindowsFileSystemAdapter.cleanupStaleStagingFiles()`.
   - Sensitive tokens (`offerSecret`, `uploadToken`, `clientToken`, `csrfToken`, `bootstrapToken`) are never logged via `AppLogger`.

6. **Platform Permissions & Android Release Config**
   - Android uses Storage Access Framework (`ACTION_OPEN_DOCUMENT`, `ACTION_OPEN_DOCUMENT_TREE`) — **no** `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE`, or `MANAGE_EXTERNAL_STORAGE`.
   - Windows MSIX design declares only `privateNetworkClientServer` (never `internetClient`).
   - Android R8 release configuration (`android/app/build.gradle.kts` + `proguard-rules.pro`) enabled with MethodChannel keep rules and property-based signing lookup (no signing secrets in code).

---

## 2. Residual Limitations & Disclosed Tradeoffs

- **Unencrypted LAN HTTP Transport:** Local P2P and browser transfers currently use HTTP (`dart:io` `HttpServer`) over private LAN interfaces so standard mobile/desktop browsers can connect to raw `http://<lan-ip>:<port>` addresses without self-signed TLS interstitials. Android's `network_security_config.xml` explicitly permits cleartext traffic for dynamic peer DHCP IPs. SimpleShare does **not** claim transport-layer TLS/E2E encryption; future paired native-to-native TLS with pinned self-signed certs remains a roadmap enhancement.
- **No Unbounded Memory Buffering on Browser Direct-Download Fallback:** When `window.showDirectoryPicker` is unavailable (non-Secure Context `http://192.168.x.x`), browser-received files assemble via `Blob` in browser memory before download trigger (`URL.revokeObjectURL` clears them afterward); very large multi-GB browser downloads without Secure Context remain constrained by the client browser's RAM limits.
