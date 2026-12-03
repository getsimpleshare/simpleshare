# SimpleShare — Security Review (Phase 6)

**Review Date:** 2026-12-03  
**Baseline Reference:** [`SECURITY_AUDIT.md`](file:///e:/SimpleShare/SECURITY_AUDIT.md)  
**Scope:** New Phase 6 surfaces (`POST /api/v1/register`, `/api/v1/text/*`, explicit clipboard sharing, `FileConflictPolicy`, Android `ACTION_SEND` intent ingestion, Windows startup registry key, opt-in trusted device fast-accept, and LocalSend v2 PoC).

---

## 1. Phase 6 Attack-Surface Review

| Feature | Threat Modelled | Implemented Control |
|---|---|---|
| **Text & Link Sharing (`/api/v1/text/offer`)** | Phishing links, XSS/script URLs (`javascript:`, `data:`), unbounded RAM exhaustion, silent spoofing | **1)** Explicit receiver consent dialog (`IncomingTextListener`) — never auto-copied or auto-opened. **2)** `SafeTextShareInspector` rejects non-HTTP(S) schemes and bounds text to `16,384` chars / `65,536` UTF-8 bytes (`413` on oversized JSON). **3)** Body size bounded at server router (`_maxJsonBodyBytes`). |
| **Explicit Clipboard Paste (`SendScreen`)** | Unauthorized background clipboard snooping | **No** `Timer`/background listener reads `Clipboard.getData`. Clipboard read executes strictly inside the user-tapped **Paste Clipboard** `OutlinedButton.icon` handler. |
| **Trusted Device Fast-Accept** | Silent drive-by file drops from previously paired hosts | **Safe-by-default:** `PairedDevice.requireConfirmation = true` and `fastAcceptEnabled = false`. Fast-accept triggers in `IncomingTransferListener` ONLY when the user explicitly enabled `fastAcceptEnabled`, explicitly disabled `requireConfirmation`, the sender matches an authenticated `isPaired` peer, destination permission exists, AND zero filename conflicts exist (`!offer.hasConflicts`). |
| **File Conflict Policies (`replace` / `skip` / `rename`)** | Accidental overwrite of user files by incoming transfer | Defaults to `FileConflictPolicy.rename` (creates `name (1).ext`). `FileConflictPolicy.replace` only activates when explicitly chosen by the receiving user on a valid path passing `TransferPathValidator` + `p.isWithin(rootCanonical, joined)`. Tested across NTFS in `phase6_features_test.dart` and implemented in `SafFileBridge.finalizeWriteStream` on Android SAF. |
| **HTTP Two-Way Registration (`/api/v1/register`)** | Device impersonation or malformed discovery injection | Parses metadata through strict `DiscoveryPacket.tryParseMap` validation (matching UDP rules), strips unverified capabilities, and rejects loopback/invalid-port records. Pairing & transfer authorization still require explicit interactive approval (`PairingSessionManager`). |
| **Android Share Sheet (`ACTION_SEND`)** | Crafted `content://` URI crashes or path leaks | `MainActivity.captureIncomingIntent` extracts only normalized stream URIs and forwards metadata via `resolveSharedUris` (`SafFileBridge.kt`) into the Send preview queue — user must still explicitly choose a peer and press **Send**. |
| **Windows Login Startup (`WindowsStartupHelper`)** | Privilege escalation / global HKLM modification | Writes strictly to user-scoped `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` using `Platform.resolvedExecutable` quoted path; requires explicit toggle in Settings (`startupEnabled` defaults to `false`). |
| **LocalSend v2 Interop PoC** | Unauthenticated `/api/localsend/v2/*` upload exposure | **Isolated** inside [`localsend_compat_poc.dart`](file:///e:/SimpleShare/lib/core/interop/localsend_compat_poc.dart) as DTO models only — NOT wired into `LocalHttpRouter` until TLS self-signed cert fingerprint pinning is added. |

---

## 2. Residual Limitations (Disclosed)

- As documented in [`SECURITY_AUDIT.md`](file:///e:/SimpleShare/SECURITY_AUDIT.md), native LAN HTTP and SimpleShare Web run over cleartext HTTP on private LAN subnets so mobile/desktop browsers connect directly to local DHCP IPv4 URLs without untrusted-CA TLS warnings. Paired native-to-native TLS with pinned fingerprints remains the next planned transport-security upgrade.
- Zero internet calls, zero analytics SDKs, zero account/cloud backends, and zero sensitive token logging were preserved across Phase 6.
