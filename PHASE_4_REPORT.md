# SimpleShare — Phase 4 Report (Local Browser Sharing / SimpleShare Web)

**Phase:** Local Browser Sharing (**SimpleShare Web**)  
**Flutter SDK:** 3.41.2 (stable) • **Dart SDK:** 3.11.0  
**Brand Identity:** Dark Emerald (`#06452D` deep forest, `#087A46` primary, `#0DAA65` emerald accent, `#E7F5ED` soft mint, `#F8FAF8` light background)

---

## 1. Implemented Features

- **SimpleShare Web (Hosted by `LocalHttpServer`)**:
  - Hosts a modular, zero-framework vanilla HTML/CSS/JS web app from `assets/web/` directly on the existing `dart:io` `HttpServer` (`/` + `/web/...` + `/api/v1/web/...`).
  - Works offline over Wi-Fi, mobile hotspots, and USB tethering without accounts, login, external signaling, or internet access.
- **Browser Home, Send & Receive**:
  - **Home View**: Displays SimpleShare logo, connected host device name & platform, connection status pill, browser client identity, session expiry, and prominent **Send Files** / **Receive Files** actions, plus expired/disconnected banners with Reconnect.
  - **Browser Send**: Single file, multiple files, `webkitdirectory` folder selection (preserving `webkitRelativePath` nested folder structure), drag-and-drop (including recursive folder traversal via `webkitGetAsEntry` where supported), item review/removal/clear, bounded `Blob.slice` incremental SHA-256 (`assets/web/js/sha256.js`) + `XMLHttpRequest` streaming uploads (`2` concurrent workers).
  - **Browser Receive**: Displays incoming transfer offers pushed over WebSocket with sender name, file count, total size, and paths; explicit Accept/Decline; optional File System Access API (`showDirectoryPicker`) direct folder writing when available in a supported context, or standard browser download fallback with SHA-256 verification acknowledgment.
- **Native App Integration (`BrowserSharingScreen`, `SendScreen`, `HomeScreen`, `DevicesHubScreen`)**:
  - Start/Stop Browser Sharing, QR code display (`http://<ip>:<port>/?token=...`), local URL + 6-digit pairing code for manual entry, Copy URL, Android system share sheet (`MainActivity.kt` `shareText`), live session expiry countdown, and connected browser client management.
  - Connected browser clients appear as live recipients in `SendScreen` so native users can send files/folders directly to a connected browser.

---

## 2. Browser Project Structure (`assets/web/`)

```text
assets/web/
├── index.html
├── css/
│   ├── styles.css
│   ├── components.css
│   └── responsive.css
├── js/
│   ├── sha256.js
│   ├── api.js
│   ├── session.js
│   ├── events.js
│   ├── transfers.js
│   ├── ui.js
│   └── app.js
└── assets/
    └── logo.png
```

---

## 3. Local Server & Transfer Engine Integration

- **Zero Duplicate Transfer Engine**: `BrowserWebRouter` (`lib/features/browser_sharing/data/browser_web_router.dart`) plugs into `LocalHttpRouter` (`lib/core/networking/local_http_router.dart`) and delegates all offer validation, receiver approval, streaming upload/download I/O, SHA-256 verification, cancellation, and history persistence directly to `TransferManager` (`lib/core/transfer/transfer_manager.dart`).
- **Routes Served**:
  - `GET /`, `GET /web/css/*`, `GET /web/js/*`, `GET /web/assets/logo.png`
  - `GET /api/v1/web/session`, `POST /api/v1/web/session/connect`, `POST /api/v1/web/session/disconnect`
  - `GET /api/v1/web/events` (WebSocket real-time events with automatic reconnect backoff)
  - `POST /api/v1/web/transfers/offer`, `GET /api/v1/web/transfers/{id}/status`
  - `PUT /api/v1/web/transfers/{id}/files/{fileId}`, `POST /api/v1/web/transfers/{id}/files/{fileId}/verify`
  - `POST /api/v1/web/transfers/{id}/accept`, `POST /api/v1/web/transfers/{id}/decline`, `POST /api/v1/web/transfers/{id}/cancel`
  - `GET /api/v1/web/transfers/{id}/files/{fileId}` (Range-capable streaming download), `POST /api/v1/web/transfers/{id}/files/{fileId}/ack`

---

## 4. Session, QR & Security Implementation

- **Session & QR Design (`BrowserSessionManager`)**:
  - Generates a cryptographically random `bootstrapToken`, `sessionId`, and 6-digit `accessCode` with a 30-minute default TTL.
  - QR URL (`http://<ip>:<port>/?token=<bootstrapToken>`) exchanges `bootstrapToken` **once** for `{ clientId, clientToken, csrfToken }` stored in `sessionStorage` and strips `?token=` via `history.replaceState`. Replaying the bootstrap token is rejected (`409 BOOTSTRAP_TOKEN_USED`), while browser refresh resumes cleanly via `clientToken`.
- **Security Controls (`BrowserSecurityGuard`, `BrowserSessionManager`, `TransferManager`)**:
  - `Host` header validation (`403 INVALID_HOST`) against bound local IPv4 addresses and `localhost` to block DNS rebinding.
  - Strict same-origin `Origin` validation (`403 ORIGIN_NOT_ALLOWED`), with no wildcard CORS (`Access-Control-Allow-Origin: *` is never set).
  - `X-SimpleShare-CSRF` header validation on state-changing requests (`403 INVALID_CSRF_TOKEN`).
  - Simultaneous browser client cap (`maxBrowserClients = 5`, `429 TOO_MANY_CLIENTS`).
  - Session ownership checks (`isOwnedByBrowserClient`) ensuring a browser client can access only its own transfers.
  - Pre-approval download blocking (`403` if downloading before explicit acceptance).
  - Pure-JS incremental `Sha256` (`sha256.js`) works on plain `http://192.168.x.x` without requiring `crypto.subtle` Secure Context.
  - **Transport Security Disclosure**: Local browser sharing operates over unencrypted local HTTP (`http://`) so standard LAN browsers can access the IP-based URL without self-signed TLS certificate errors; SimpleShare does not claim transport-layer E2E encryption over plain HTTP.

---

## 5. Verification & Test Results

- `flutter pub get`: **Passed**.
- `dart format .`: **Passed** (`107` files formatted cleanly).
- `flutter analyze --no-pub`: **Passed** (`No issues found!`).
- `flutter test --no-pub -r expanded`: **41/41 tests passed**:
  - `test/browser_sharing/browser_session_manager_test.dart` (3 tests): token generation, bootstrap replay protection, `clientToken` refresh, client connection limit (`429`), wrong access code rejection, revocation, and User-Agent client labels.
  - `test/browser_sharing/browser_web_e2e_test.dart` (1 comprehensive E2E test): web asset serving & security headers (`nosniff`, `DENY`), `Host` & `Origin` validation, CSRF enforcement, traversal manifest rejection, WebSocket event delivery, multi-file nested folder browser upload with SHA-256 verification, pre-approval download blocking, native-to-browser streaming download with SHA-256 ack, and session revocation closing WebSocket (`4401`).
  - `test/browser_sharing/browser_dom_smoke_test.dart` (1 live browser test): verified **real Google Chrome (`158.0.8127.37`)** and **real Microsoft Edge (`158.0.4370.45`)** loading SimpleShare Web over HTTP, executing the modular JS app, authenticating via QR `bootstrapToken`, connecting WebSocket, and rendering the connected workspace.
  - All Phase 1, Phase 2, and Phase 3 tests (36 tests) continued to pass.

---

## 6. Known Limitations & Remaining Work

1. **Windows Executable Build**: `Visual Studio Build Tools 2022 17.14.23` on this machine is incomplete (`Unable to find suitable Visual Studio toolchain`), so native Windows `.exe` compilation/launch was not executed here.
2. **Android Build & Cross-Device Hardware Testing**: `flutter doctor` reported unaccepted Android SDK licenses and no connected physical Android device or emulator on this host, so physical Android Chrome ↔ Windows app and Android app ↔ desktop browser transfers over Wi-Fi/hotspot remain to be tested on target hardware.
3. **Browser Directory Writing**: Direct nested-folder disk writing via `window.showDirectoryPicker()` requires a browser Secure Context (`https://` or `localhost`); on plain `http://192.168.x.x` LAN URLs, SimpleShare Web honestly falls back to individual file downloads while preserving SHA-256 verification.
