# SimpleShare — Apple Browser Compatibility Matrix

This document records browser compatibility for **SimpleShare Web** across macOS, iPhone, iPad, Windows, and Android **without** requiring an Apple Developer Program account, App Store listing, or native iOS/macOS app install.

## Test Status Legend

- **Tested**: Verified directly in automated unit, integration, or live headless browser DOM tests on Windows in this repository.
- **Partially tested**: Protocol, HTTP headers, asset serving, and JS logic verified by automated tests; physical Apple hardware rendering/gesture/Safari runtime behavior requires manual verification on Apple devices.
- **Not tested**: Not executed on physical hardware or Apple WebKit in this environment (Windows host only).

## Compatibility Matrix

| Browser / Platform | Pairing (QR + 6-Digit Code) | Android -> Browser Download | Browser -> Android Upload | Multi-File Selection & Download | Large-File Streaming | Status |
|---|---|---|---|---|---|---|
| **Windows Chrome** | Tested (live DOM smoke) | Tested (E2E + live server) | Tested (E2E + XHR stream) | Tested | Tested | **Tested** |
| **Windows Edge** | Tested (live DOM smoke) | Tested (E2E + live server) | Tested (E2E + XHR stream) | Tested | Tested | **Tested** |
| **Android Chrome** | Partially tested (shared Chromium engine) | Partially tested | Partially tested | Partially tested | Partially tested | **Partially tested** |
| **macOS Safari** | Partially tested (UA + token flow) | Partially tested (RFC 5987 `Content-Disposition` verified) | Partially tested (`XMLHttpRequest` PUT stream) | Partially tested (per-file Save links + staggered download) | Partially tested (native stream > 64 MB) | **Not tested** on physical Mac |
| **macOS Chrome** | Partially tested (UA + Chromium parity) | Partially tested | Partially tested | Partially tested | Partially tested | **Not tested** on physical Mac |
| **iOS Safari (iPhone)** | Partially tested (UA + `viewport-fit=cover` + 16px code input) | Partially tested (native stream > 16 MB + per-file Save fallback) | Partially tested (Photo Library + Files app pickers) | Partially tested (duplicate filename disambiguation) | Partially tested (native stream > 16 MB; keep Safari foregrounded) | **Not tested** on physical iPhone |
| **iPadOS Safari (iPad)** | Partially tested (`MacIntel` + `maxTouchPoints > 1` detection) | Partially tested | Partially tested | Partially tested | Partially tested | **Not tested** on physical iPad |

## Implemented Apple Compatibility Enhancements

1. **RFC 6266 / RFC 5987 `Content-Disposition` (`lib/core/transfer/transfer_manager.dart`)**:
   - Sends `attachment; filename="<ascii>"; filename*=UTF-8''<encoded>` so macOS/iOS Safari preserve spaces, parentheses, and Unicode filenames instead of literal `%20`.
2. **Zero-RAM Native Streaming Downloads (`assets/web/js/transfers.js`, `assets/web/js/api.js`)**:
   - Files larger than `16 MB` on iOS/iPadOS (or `64 MB` on desktop) when File System Access API (`showDirectoryPicker`) is unavailable stream directly from `/api/v1/web/transfers/{id}/files/{fileId}?token=...` via the browser's native download manager without buffering chunks in JS memory.
   - Server `TransferManager.streamOutgoingFileForBrowser` computes streaming SHA-256 and broadcasts `transfer_update` WebSocket progress events.
3. **iOS/iPadOS Photo Library & Duplicate Filename Handling (`assets/web/index.html`, `assets/web/js/app.js`, `assets/web/js/transfers.js`, `assets/web/js/ui.js`)**:
   - Added a dedicated **Photos & Videos** (`accept="image/*,video/*"`) picker alongside **Select Files** on touch/Apple mobile devices.
   - Disambiguates identical filenames (e.g., multiple `image.jpg` picks from iOS Photo Library) using `(2)`, `(3)` suffixes while deduplicating exact `(name, size, lastModified)` repeats.
4. **Safari Mobile Viewport, Safe Areas & Adaptive Dark Mode (`assets/web/index.html`, `assets/web/css/styles.css`, `assets/web/css/responsive.css`)**:
   - Added `viewport-fit=cover`, `100dvh`, `env(safe-area-inset-*)`, `16px` mobile input sizing (prevents iOS auto-zoom), `44px` minimum touch targets, and `@media (prefers-color-scheme: dark)` emerald dark mode.

## Security & Network Guarantees Preserved

- Local LAN HTTP server only (`Host` header + `Origin` validation via `BrowserSecurityGuard`; no wildcard CORS).
- 6-digit pairing code or QR bootstrap token exchanged for short-lived `clientToken` + `X-SimpleShare-CSRF`.
- Explicit receiver approval required on both Android host and browser before any transfer bytes flow.
- Path traversal protection, upload concurrency limits, session expiry/revocation, and pure-JS SHA-256 verification (works on plain `http://192.168.x.x` without `crypto.subtle`).
- Note: Plain LAN HTTP (`http://<lan-ip>:<port>`) does **not** claim HTTPS or end-to-end TLS encryption; keep transfers on trusted local Wi-Fi/hotspots.
