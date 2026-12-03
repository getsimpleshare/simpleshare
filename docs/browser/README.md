# Browser Sharing (SimpleShare Web) Architecture

Implemented in [`lib/features/browser_sharing/`](file:///e:/SimpleShare/lib/features/browser_sharing) and [`assets/web/`](file:///e:/SimpleShare/assets/web).

> **Important Distinction:** **SimpleShare Web** runs locally inside the Android or Windows host app on private LAN IPv4 addresses. It is completely separate from the public informational promotional site in [`website/`](file:///e:/SimpleShare/website).

## 1. Embedded Serving & Session Lifecycle

- `BrowserSessionManager` starts a time-limited session (`15 / 30 / 60 min` TTL) generating a QR URL (`http://<lan-ip>:<port>/?token=<bootstrapToken>`) and a `6`-digit manual `accessCode`.
- `BrowserWebRouter` serves static HTML/CSS/JS assets directly from Flutter's bundle without external CDNs or internet resources.

## 2. Authentication & Security Flow

1. Opening the QR URL sends `bootstrapToken` once to `POST /api/v1/web/session/connect`; `session.js` immediately strips `?token=` via `window.history.replaceState`.
2. Subsequent calls carry `Authorization: Bearer <clientToken>` and `X-SimpleShare-CSRF: <csrfToken>` stored solely in browser `sessionStorage`.
3. `BrowserSecurityGuard` validates every request's `Host` header against active host IPv4 addresses/`localhost` (DNS rebinding protection), enforces strict `Origin` matching, caps concurrent clients at `5`, and isolates transfer access per `clientId`.

## 3. Streaming Upload & Download Behavior

- **Uploads:** `transfers.js` chunks/streams blobs via `PUT /api/v1/web/transfers/{id}/files/{fileId}` with `X-SimpleShare-Offset` resume retry (`POST /resume`) and incremental `Sha256` digest verification.
- **Downloads:** Writes directly to disk via File System Access API (`showDirectoryPicker`, `512 KiB` coalesced writes) when in a Secure Context (`localhost`), or streams `Blob` downloads cleanly on plain LAN HTTP (`http://192.168.x.x`).
- Verified against real headless Google Chrome `158` and Microsoft Edge `158` (`test/browser_sharing/browser_dom_smoke_test.dart`, `browser_web_e2e_test.dart`).
