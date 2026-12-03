# Security Model & Threat Considerations

Baseline & launch audits: [`SECURITY_AUDIT.md`](file:///e:/SimpleShare/SECURITY_AUDIT.md), [`SECURITY_REVIEW_PHASE_6.md`](file:///e:/SimpleShare/SECURITY_REVIEW_PHASE_6.md), [`FINAL_SECURITY_AUDIT.md`](file:///e:/SimpleShare/FINAL_SECURITY_AUDIT.md).

## 1. Pairing & Authentication Flow

- **QR Pairing:** Host displays QR payload (`PairingQrPayload`) containing a single-use `Random.secure()` token (`3 min` TTL) and endpoint metadata. Scanner connects and presents consent dialog on receiver.
- **Manual IP Pairing:** Users enter IP/port; receiver still receives an interactive incoming pairing prompt (`ConnectionManager` / `PairingSessionManager`).
- **Token Hygiene:** Constant-time comparison (`PairingTokenGenerator.constantTimeEquals`) validates pairing secrets, offer secrets, bearer upload tokens, and browser CSRF tokens. Sensitive tokens are excluded from `AppLogger`.

## 2. Filesystem & Path Validation (`TransferPathValidator`)

- Blocks `..`, `.`, leading `/` or `\`, drive prefixes (`C:`), null bytes, control chars, invalid Windows filename characters (`<>:"|?*`), Windows DOS device names (`CON`, `PRN`, `AUX`, `NUL`, `COM1–COM9`, `LPT1–LPT9`), and `.simpleshare.part` spoofing.
- Confirms canonical target falls inside root directory (`p.isWithin(rootCanonical, joined)`).
- Folder traversal uses `followLinks: false` and ignores symlinks/junctions (`entity is Link`).

## 3. SimpleShare Web Isolation (`BrowserSecurityGuard`)

- **Single-use QR `bootstrapToken`:** Redeemed once via `/api/v1/web/session/connect` and scrubbed from browser URL via `history.replaceState`. Replays fail with `409 BOOTSTRAP_TOKEN_USED`.
- **Host / Origin / CSRF:** Rejects unexpected `Host` headers (`403 INVALID_HOST`), disallowed cross-origins (`403 ORIGIN_NOT_ALLOWED`), and state-changing calls missing `X-SimpleShare-CSRF` (`403 INVALID_CSRF_TOKEN`).
- **Client Limits & Isolation:** Max `5` concurrent browser clients (`maxBrowserClients`); `TransferManager.isOwnedByBrowserClient` isolates transfers between browser clients.

## 4. Residual Threat Considerations & Planned Controls

- **Unencrypted LAN HTTP:** Transfers currently run over cleartext HTTP on private LAN subnets so browsers do not fail on self-signed TLS warnings. Do not claim transport encryption today; advise users to stay on trusted private networks.
- **Planned:** Self-signed certificate pinning for paired native-to-native peers (also gating any future activation of LocalSend v2 endpoints in `localsend_compat_poc.dart`).
