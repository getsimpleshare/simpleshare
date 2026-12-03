# Local HTTP & WebSocket API Reference

Defined in [`network_constants.dart`](file:///e:/SimpleShare/lib/core/constants/network_constants.dart), [`local_http_router.dart`](file:///e:/SimpleShare/lib/core/networking/local_http_router.dart), and [`browser_web_router.dart`](file:///e:/SimpleShare/lib/features/browser_sharing/data/browser_web_router.dart).

## 1. Native Peer API (`/api/v1/*`)

| Method & Path | Purpose | Auth / Notes |
|---|---|---|
| `GET /api/v1/health` | Basic server liveness metadata | Unauthenticated LAN probe |
| `GET /api/v1/device` | Public device identity & capabilities | Unauthenticated LAN probe |
| `POST /api/v1/register` | Two-way HTTP discovery registration | Strict `DiscoveryPacket.tryParseMap` validation |
| `POST /api/v1/pairing/request` | Initiate QR or manual pairing handshake | Requires receiver consent + optional QR token |
| `POST /api/v1/pairing/cancel` | Cancel pending handshake | Bound to handshake session |
| `POST /api/v1/transfers/offer` | Propose manifest & transfer ID | Returns scoped `offerSecret`; waits for receiver accept |
| `GET /api/v1/transfers/{id}/status` | Poll approval / active state / upload token | Requires `offerSecret` |
| `POST /api/v1/transfers/{id}/accept` / `decline` / `cancel` | Accept (loopback UI only), decline, or cancel | Non-loopback accept/decline rejected (`403`) |
| `POST /api/v1/transfers/{id}/resume` | Query partial staging byte offsets | Requires `uploadToken` |
| `PUT /api/v1/transfers/{id}/files/{fileId}` | Stream raw file bytes (`X-SimpleShare-Offset`, optional gzip) | Requires `uploadToken`; enforces `<= expectedTotalSize` |
| `POST /api/v1/transfers/{id}/files/{fileId}/verify` | Confirm SHA-256 & trigger promotion | Requires `uploadToken` |
| `POST /api/v1/text/offer` | Propose offline text/URL snippet (`<= 64 KB`) | Explicit receiver dialog (`IncomingTextListener`) |

## 2. Browser Sharing API (`/api/v1/web/*`)

| Method & Path | Purpose | Auth / Guards |
|---|---|---|
| `GET /`, `/web/css/*`, `/web/js/*`, `/web/assets/*` | Serve SimpleShare Web static bundle | `Host` guard + security headers (`nosniff`, `DENY`) |
| `GET /api/v1/web/session` | Fetch active session & host metadata | `Host` / `Origin` check |
| `POST /api/v1/web/session/connect` | Exchange single-use `bootstrapToken` or `6`-digit `accessCode` | Returns `clientToken` + `csrfToken` |
| `POST /api/v1/web/session/disconnect` | Disconnect connected browser client | `Bearer` + `X-SimpleShare-CSRF` |
| `GET /api/v1/web/events?token=...` | WebSocket real-time offer/update stream | `clientToken` |
| `POST /api/v1/web/transfers/offer`, `/accept`, `/decline`, `/cancel`, `/resume` | Browser transfer control | `Bearer` + `CSRF` + client ownership check |
| `PUT /api/v1/web/transfers/{id}/files/{fileId}` | Stream upload from browser (`X-SimpleShare-Offset`) | `Bearer` + `CSRF` + client ownership check |
| `GET /api/v1/web/transfers/{id}/files/{fileId}` | Stream download to browser (`Content-Length`) | `Bearer` + client ownership check |
| `POST /api/v1/web/transfers/{id}/files/{fileId}/verify` or `/ack` | Finalize upload / download verification | `Bearer` + `CSRF` |

## 3. Isolated Protocol PoC (`localsend_compat_poc.dart`)

`LocalSendDeviceDto` and `LocalSendPrepareUploadRequest` exist solely as unit-tested reference models (`test/phase6/phase6_features_test.dart`) and are **not** registered on `LocalHttpRouter`.
