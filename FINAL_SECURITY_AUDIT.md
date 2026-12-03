# SimpleShare — Final Security Audit (Phase 7)

**Audit Date:** 2026-12-03  
**Scope:** Native Android & Windows app (`lib/`, `android/`, `windows/`), SimpleShare Web (`assets/web/`), and the standalone promotional website (`website/`).  
**Status Classification:** All listed controls were reviewed in source code and covered by unit/E2E/DOM tests where noted; transport-level TLS remains an explicit residual limitation disclosed below.

---

## 1. Security Review Matrix

| Area | Control Verified in Codebase & Tests | Priority / Finding |
|---|---|---|
| **UDP Discovery & HTTP Fallback** | `DiscoveryPacket.tryParseMap` enforces schema checks, loopback rejection, and valid port ranges (`udp_multicast_live_test.dart`, `phase6_features_test.dart`). | Low — unauthenticated LAN discovery exposes chosen alias, generated ID, platform, and listening port on local subnet only. |
| **Device Identity & Persistence** | Random device UUID + editable alias stored locally via `shared_preferences`. Paired peer records persist locally and can be removed cleanly (`forgetPeer`). | Pass — zero cloud identifiers or device telemetry. |
| **Pairing & Temporary Tokens** | `PairingSessionManager` uses `Random.secure()` single-use `3`-minute QR secrets and `PairingTokenGenerator.constantTimeEquals` (`pairing_session_manager_test.dart`, `connection_handshake_e2e_test.dart`). | Pass — replay rejected cleanly. |
| **Transfer Authorization & Resume** | Pending offers get a scoped `offerSecret`. Upload bearer tokens (`24`-byte `Random.secure()`, `2 h` TTL) issue strictly **after** explicit Accept (`TransferManager`). Resumed uploads verify byte offsets and re-hash `[0..offset)` in `LocalFileDestination` and `SafFileBridge.kt`. | Pass — `transfer_manager_e2e_test.dart` verifies unauthorized upload rejection, decline, cancellation, and partial resume. |
| **Browser Sharing (`SimpleShare Web`)** | QR single-use `bootstrapToken` exchanged once then scrubbed via `history.replaceState`; 6-digit `accessCode` fallback; `maxBrowserClients = 5`; strict `BrowserSecurityGuard` `Host` & `Origin` validation; `X-SimpleShare-CSRF`; client transfer ownership isolation; static security headers (`nosniff`, `DENY`, `no-referrer`, `no-store`). | Pass — verified in `browser_web_e2e_test.dart` & headless Chrome/Edge `browser_dom_smoke_test.dart`. |
| **Path Traversal, Filename & Symlinks** | `TransferPathValidator` rejects `..`, `.`, leading `/` or `\`, drive prefixes (`C:`), null bytes, Windows reserved DOS names, and `.simpleshare.part` spoofing; enforces `p.isWithin(rootCanonical, joined)`; skips symlinks (`followLinks: false`). | Pass — verified in `transfer_manager_e2e_test.dart` & `phase5_optimization_test.dart`. |
| **File Integrity & Conflict Safety** | Whole-file SHA-256 verification precedes atomic rename from `.simpleshare.part`; mismatches return `422` and delete staging files immediately; `FileConflictPolicy` defaults to `rename`. | Pass — verified in `transfer_integrity_test.dart`, `transfer_manager_e2e_test.dart`, `phase6_features_test.dart`. |
| **Text / Link & Clipboard** | Payload capped at `65,536` UTF-8 bytes / `16,384` chars; `SafeTextShareInspector` rejects `javascript:` / `data:` URLs; explicit on-tap Paste only (zero background clipboard timer). | Pass — `phase6_features_test.dart`. |
| **Android Permissions & Network Config** | Uses SAF (`SafFileBridge.kt`) with zero `READ/WRITE/MANAGE_EXTERNAL_STORAGE`. `CAMERA` requested only for QR scan. R8 enabled with `-keep` rules (`proguard-rules.pro`). | **Residual Disclosure (Low/Medium for untrusted public Wi-Fi):** `network_security_config.xml` sets `cleartextTrafficPermitted="true"` for dynamic peer DHCP LAN IPs. |
| **Windows Capabilities & Startup** | `MSIX_PACKAGING.md` & `AppxManifest.template.xml` omit `internetClient` and declare only `privateNetworkClientServer`. Startup helper writes strictly to user-scoped `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` only when toggled ON. | Pass — unverified live MSIX install pending Visual Studio C++ build toolchain. |
| **Promotional Website Security** | `website/public/_headers` configures `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, strict `Permissions-Policy`, and `Content-Security-Policy` (`default-src 'self'`). Zero analytics/ad scripts; `.env` excluded in `.gitignore`. | Pass (`tsc -b && vite build` + Chrome route verification). |
| **Secrets & Logs Inspection** | `android/key.properties`, `*.jks`, `*.keystore`, `.env*` excluded via `.gitignore`. Templates (`android/key.properties.example`, `website/.env.example`) contain placeholders only. Sensitive tokens are excluded from `AppLogger`. | Pass — no secrets committed in source. |

---

## 2. Explicit Security Disclosure (Honesty Requirement)

- **No Transport-Layer TLS Encryption Claimed:** Both native P2P HTTP transfers and SimpleShare Web currently use LAN HTTP (`dart:io` `HttpServer`) so any nearby Chrome/Edge browser can visit `http://<lan-ip>:<port>` without untrusted-certificate security blocks. **SimpleShare does not claim TLS or end-to-end encryption.** Users are advised in-app, on the website, and in `PRIVACY_POLICY.md` / `TERMS_AND_CONDITIONS.md` to use SimpleShare only on trusted private Wi-Fi, hotspot, or USB networks.
- **Release Signing Pending Store Publication:** Android `flutter build appbundle --release` succeeded using the debug fallback keystore because `android/key.properties` is intentionally left unconfigured until production keystore provisioning. Play Console release requires signing with the production release key.
