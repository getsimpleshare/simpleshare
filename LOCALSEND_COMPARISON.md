# SimpleShare vs. LocalSend — Technical Comparison

**Reference Repositories:** `https://github.com/localsend/localsend` • `https://github.com/localsend/protocol`  
**Comparison Scope:** Protocol v2.0 architecture, discovery, pairing, file streaming, browser sharing, platform ergonomics, and security controls.

---

## 1. Architecture & State Management Comparison

| Dimension | LocalSend | SimpleShare (Phases 1–6) | Engineering Decision / Rationale |
|---|---|---|---|
| **App Framework** | Flutter + Dart across mobile/desktop | Flutter + Dart (`3.41.2` / `3.11.0`) targeting Android, Windows, Web companion | Preserved Flutter shared UI + native `MethodChannel` (`SafFileBridge.kt`) and `dart:ffi` (`bcrypt.dll`) bridges. |
| **State Management** | `refena_flutter` | `flutter_riverpod` (`^3.3.2`) | Kept Riverpod providers (`core_providers.dart`, `sendSelectionProvider`, `transferSettingsProvider`) without disruptive migration. |
| **Native Crypto / Hashing** | Rust FFI (`rust/` + TLS certs + hashing) | Windows CNG `bcrypt.dll` SHA-256 via `dart:ffi` (`windows_bcrypt_sha256.dart`) + Kotlin `MessageDigest` in `SafFileBridge.kt` | Avoids Rust toolchain dependency while delivering hardware SHA-NI/AVX2 speed on Windows (`668.47 MB/s` peak in Phase 5 baseline vs `82.46 MB/s` pure Dart) and accurate SAF resume prefix hashing on Android. |

---

## 2. Discovery & Device Registration

| Mechanism | LocalSend Protocol v2 | SimpleShare Implementation |
|---|---|---|
| **Multicast Group / Port** | `224.0.0.167:53317` UDP multicast | `239.255.42.99:45454` UDP multicast (`UdpMulticastTransport`) + UDP broadcast fallback (`UdpBroadcastTransport`) |
| **HTTP Registration Fallback** | `POST /api/localsend/v2/register` + subnet HTTP scans when multicast is dropped | **Added in Phase 6:** `POST /api/v1/register` (`LocalHttpRouter`) + `DiscoveryService.probePeerHttp` & `probeKnownEndpoints` (gateway `.1` + saved paired peers) marking peers with `DiscoverySource.httpRegister` |
| **Android Multicast Handling** | Native `WifiManager.MulticastLock` | `AndroidMulticastLock` MethodChannel (`MainActivity.kt`) |
| **Network Diagnostics UX** | Network troubleshooting sheet & AP-isolation notes | **Added in Phase 6:** `showDiscoveryTroubleshootingDialog` in `discovery_troubleshooting_sheet.dart`, surfacing active IPv4 subnet cards, AP-isolation & Windows Private-profile firewall guidance, and manual IP fallback |

---

## 3. Transfer Preparation, Approval & Streaming

| Stage | LocalSend Protocol v2 | SimpleShare Implementation |
|---|---|---|
| **Transfer Offer & Consent** | `POST /api/localsend/v2/prepare-upload` returns `sessionId` + per-file upload tokens after receiver accepts | `POST /api/v1/transfers/offer` issues a scoped `offerSecret`; receiver must explicitly Accept (`transferId` + `uploadToken` with `2 h` TTL) before uploads start. Per-device `fastAcceptEnabled` requires explicit opt-in AND disabling `requireConfirmation`. |
| **File Streaming & Concurrency** | `POST /api/localsend/v2/upload?sessionId=...&fileId=...&token=...` raw binary streaming | Persistent `HttpClient` pools + `addStream(...)` backpressure (`TransferHttpClient`), default `4` concurrent workers (`TransferQueue`), `512 KiB` chunked disk I/O + coalesced writes (`LocalFileSource` / `LocalFileDestination`), `.simpleshare.part` staging + SHA-256 verify before atomic promotion. |
| **Conflict Handling** | Auto-rename / Quick Save overwrite preferences | **Added in Phase 6:** `FileConflictPolicy` (`rename`, `skip`, `replace`), defaulting safely to `rename` while letting users choose `skip` or `replace` per incoming offer across Windows NTFS and Android SAF (`SafFileBridge.finalizeWriteStream`). |
| **Text & Link Sharing** | Text transfers via `prepare-upload` (`text/plain`) with copy/preview actions | **Added in Phase 6:** Dedicated offline text/link share pipeline (`TextShareManager`, `POST /api/v1/text/offer`), `64 KB` (`65,536 B`) UTF-8 cap, offline URL preview (`SafeTextShareInspector`), and explicit receiver modal (`IncomingTextListener`) — zero background clipboard polling or auto-open links. |

---

## 4. Browser Sharing (`SimpleShare Web`) vs. LocalSend Web Send/Receive

- **LocalSend Web** (`web.localsend.org` / local HTTP server): Serves minimal browser UI for receiving/sending via WebRTC (cloud/STUN signaling on public `web.localsend.org`) or local HTTP reverse download mode.
- **SimpleShare Web (100% Offline):** Hosted directly from Flutter's embedded `LocalHttpServer` + `BrowserWebRouter` (`assets/web/*`) using pure LAN HTTP/WebSocket with QR single-use `bootstrapToken` + `6`-digit `accessCode` fallback, strict `Host` / `Origin` / `X-SimpleShare-CSRF` enforcement, `maxBrowserClients = 5`, and File System Access `512 KiB` coalesced writes (with safe `Blob` fallback on non-HTTPS origins). Zero STUN/TURN servers or public web dependency.

---

## 5. Isolated LocalSend v2 Interoperability PoC

An isolated, schema-level proof-of-concept was implemented in [`localsend_compat_poc.dart`](file:///e:/SimpleShare/lib/core/interop/localsend_compat_poc.dart):
- **`LocalSendProtocolConstants`**: Documents `224.0.0.167`, port `53317`, version `'2.0'`, `/api/localsend/v2/register`, `/api/localsend/v2/prepare-upload`, `/api/localsend/v2/upload`, `/api/localsend/v2/cancel`.
- **`LocalSendDeviceDto` & `LocalSendPrepareUploadRequest`**: Tested round-trip JSON parsing and serialization (`test/phase6/phase6_features_test.dart`) without coupling or exposing unencrypted LocalSend wire routes into SimpleShare's production `LocalHttpRouter`.
- **Why Kept Isolated (For Now):** Production SimpleShare relies on random per-peer pairing secrets and explicit `/api/v1/pairing/*` trust records, whereas LocalSend v2 cross-app interop uses HTTPS with self-signed TLS certificate SHA-256 fingerprints (`fingerprint`). Enabling unauthenticated cleartext LocalSend endpoints on SimpleShare's listener without TLS fingerprint pinning would weaken SimpleShare's consent/origin boundaries.
