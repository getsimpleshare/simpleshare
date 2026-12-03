# SimpleShare — Share files. Not your data.

**Share freely. Connect directly.**

SimpleShare is an offline, peer-to-peer local network file-sharing platform designed for fast, private, and reliable transfers across **Android**, **Windows**, and **web browsers (SimpleShare Web)** over Wi-Fi, mobile hotspots, Ethernet, and USB tethering—without cloud uploads, accounts, or internet dependencies.

---

## 1. Product Vision

Moving files between phones and desktops shouldn't require uploading personal data to the cloud or creating accounts. SimpleShare keeps discovery, consent, verification, and streaming strictly inside your local area network.

---

## 2. Features

- **Offline LAN Transfers:** Direct device-to-device HTTP streaming (`dart:io`) over Wi-Fi, mobile hotspots, Ethernet, and USB tethering.
- **Multi-Layer Local Discovery:** UDP multicast (`239.255.42.99:45454`), subnet broadcast, two-way HTTP registration (`POST /api/v1/register`), QR pairing, and Manual IP connection, paired with an in-app Network Troubleshooting guide.
- **SimpleShare Web (Browser Sharing):** Host an embedded web companion directly from Android or Windows so Chrome or Edge browsers can send and receive files via single-use QR tokens or a 6-digit fallback code without installing the app.
- **High-Throughput Streaming Engine:** `512 KiB` buffered disk/SAF I/O, persistent keep-alive HTTP pools, bounded `4`-worker concurrency, byte-offset resume, atomic `.simpleshare.part` staging, optional gzip compression for eligible text/JSON/code files, and Screen Wake Lock while transferring.
- **Hardware-Accelerated Verification:** Windows CNG (`bcrypt.dll` via `dart:ffi`) SHA-256 verification and Android SAF prefix SHA-256 hashing (`SafFileBridge.kt`).
- **Folder & Conflict Handling:** Transfers single files, nested folder trees, and empty directories while preserving structure, with receiver-selectable `FileConflictPolicy` (`rename`, `skip`, `replace`).
- **Offline Text, URL & Clipboard Sharing:** `64 KB`-capped offline text/link offers with safe URL preview and explicit on-tap clipboard paste (zero background clipboard monitoring).
- **Everyday Ergonomics:** Paired device Favorites, aliases, recent devices, opt-in per-device fast-accept, Android Share Sheet (`ACTION_SEND` / `ACTION_SEND_MULTIPLE`), Windows drag-and-drop (`desktop_drop`), keyboard shortcuts (`Ctrl+1..5`, `F5`), optional Windows per-user startup, and English/Hindi localization.

---

## 3. Supported Platforms

| Platform | Status | Notes |
|---|---|---|
| **Android** | Implemented & AAB Release Built (`com.simpleshare.simpleshare`) | Uses SAF storage & Foreground Service; requires production keystore + physical device QA before Play release |
| **Windows (x64)** | Implemented in Flutter/Dart/Win32 | Windows `.exe`/MSIX release build requires Visual Studio 2022 Desktop C++ toolchain |
| **SimpleShare Web (Chrome / Edge)** | Implemented & Verified in Chrome `158` / Edge `158` | Embedded inside Android & Windows apps; served over LAN HTTP |
| **Promotional Website (`website/`)** | Implemented & Built (`vite build`) | Separate static React/TypeScript informational site (`/`, `/about`, `/privacy`, `/terms`) |

> macOS, Linux, and iOS are **not** currently implemented or supported.

---

## 4. Architecture Overview

```text
+-------------------------------------------------------------------+
|                     SimpleShare Presentation                      |
|   Home • Nearby Devices • Send • Receive • Browser Sharing • Settings
+-------------------------------------------------------------------+
|                     Riverpod State & Orchestration                |
|   core_providers • ConnectionManager • TransferManager • TextShareManager
+-------------------------------------------------------------------+
|          Discovery & Pairing        |      Streaming Engine       |
| UDP Multicast/Broadcast • HTTP Reg. | Keep-Alive HTTP • 512KiB IO |
| QR Single-Use Tokens • PIN Fallback | Resume • SHA-256 • Compression
+-------------------------------------------------------------------+
|     Android Native (Kotlin/SAF)     |    Windows Native (Win32)   |
|  SafFileBridge • MulticastLock      |  bcrypt.dll CNG • Drop/Run  |
|  TransferForegroundService • Share  |  SetThreadExecutionState    |
+-------------------------------------------------------------------+
        | Embedded Local Server (`BrowserWebRouter` -> `assets/web/`)
        v
  Chrome / Edge LAN Client (QR bootstrap + CSRF + WebSocket progress)
```

Detailed documentation lives under [`docs/`](file:///e:/SimpleShare/docs).

---

## 5. Technology Stack

- **Application UI & State:** Flutter `3.41.2` (Dart `3.11.0`), `flutter_riverpod`, `flutter_localizations`, `shared_preferences`
- **Networking & Browser:** `dart:io` `HttpServer`, `HttpClient`, `RawDatagramSocket` UDP multicast/broadcast, embedded HTML/CSS/JS companion (`assets/web/`)
- **Native Integrations:** Kotlin (`MainActivity.kt`, `SafFileBridge.kt`, `TransferForegroundService.kt`), Windows C++ runner + `dart:ffi` (`bcrypt.dll`, `kernel32.dll`)
- **Promotional Website (`website/`):** React `18`, TypeScript `5`, Vite `5`

---

## 6. Screenshots

| Surface | Preview Status |
|---|---|
| **SimpleShare Web (Chrome)** | ![SimpleShare Web Workspace](website/public/screenshots/simpleshare-web-live.png) |
| **Android Native App** | `[Placeholder — capture genuine screenshots from signed Android hardware build]` |
| **Windows Native App** | `[Placeholder — capture genuine screenshots after Visual Studio C++ Windows build]` |

---

## 7. Installation & Development Setup

### Prerequisites
- Flutter SDK (`3.41.2+` stable) & Dart (`3.11.0+`)
- Android SDK + JDK `17` (for Android builds)
- Visual Studio 2022 with **Desktop development with C++** (for Windows builds)
- Node.js `v20+` and npm (for `website/`)

### Setup

```bash
flutter pub get
cd website && npm ci && cd ..
```

### Run & Verify

```bash
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter test benchmark/transfer_benchmark_test.dart
cd website && npm run build
```

---

## 8. Build Instructions

### Android App Bundle (`.aab`)
1. Copy `android/key.properties.example` to `android/key.properties` and configure your local keystore path and credentials (never commit `android/key.properties` or `.jks` files).
2. Run:
   ```bash
   flutter build appbundle --release
   ```

### Windows Release & MSIX
1. Ensure Visual Studio 2022 Desktop C++ workload is installed.
2. Review capability & identity guidelines in [`windows/MSIX_PACKAGING.md`](file:///e:/SimpleShare/windows/MSIX_PACKAGING.md) and [`windows/AppxManifest.template.xml`](file:///e:/SimpleShare/windows/AppxManifest.template.xml).
3. Run:
   ```powershell
   flutter build windows --release
   ```

### Promotional Website
See [`WEBSITE_DEPLOYMENT.md`](file:///e:/SimpleShare/WEBSITE_DEPLOYMENT.md) and [`website/.env.example`](file:///e:/SimpleShare/website/.env.example).

---

## 9. Security & Privacy Overview

- **Local Processing Only:** No cloud uploads, mandatory login, remote signaling, ads, or analytics SDKs.
- **Explicit Consent:** Transfers require receiver approval and issue short-lived bearer tokens via `Random.secure()`; SimpleShare Web enforces single-use QR bootstrap tokens, strict `Host` and `Origin` checks, `X-SimpleShare-CSRF`, and per-client ownership isolation.
- **Integrity & Path Safety:** SHA-256 verification precedes atomic promotion from `.simpleshare.part`; symlink and path-traversal attacks are blocked by `TransferPathValidator`.
- **Important Transport Disclosure:** Native LAN HTTP and SimpleShare Web transfers currently run over unencrypted HTTP within private LAN subnets so mobile/desktop browsers connect directly to dynamic local IPs without certificate errors. SimpleShare does **not** claim transport-layer TLS encryption today; use only on trusted local networks.

See [`SECURITY.md`](file:///e:/SimpleShare/SECURITY.md), [`FINAL_SECURITY_AUDIT.md`](file:///e:/SimpleShare/FINAL_SECURITY_AUDIT.md), and [`PRIVACY_POLICY.md`](file:///e:/SimpleShare/PRIVACY_POLICY.md).

---

## 10. Roadmap

- `v0.1.0 — Core Networking`: UDP multicast discovery, local HTTP server, network interface classification (Completed)
- `v0.2.0 — Pairing and File Transfers`: QR/manual pairing handshake & streaming file transfers (Completed)
- `v0.3.0 — Browser Sharing`: SimpleShare Web embedded server & WebSocket UI (Completed)
- `v0.4.0 — Performance and Security`: `bcrypt.dll` SHA-256, `512 KiB` buffered I/O, SAF prefix hashing, security hardening (Completed)
- `v0.5.0 — Feature Completeness`: HTTP registration fallback, offline text/link sharing, conflict policies, Android Share Sheet, Windows polish, EN/HI localization (Completed)
- `v1.0.0 — Production Launch`: Promotional website, legal drafts, release signing, Windows VS C++ build & hardware matrix QA, store submission (In Progress — toolchain & signing provisioning remaining)
- **Post-v1.0 Planned:** Optional pinned self-signed TLS encryption for paired native-to-native peers & cross-app protocol interop hardening.

---

## 11. Contributing & Governance

Read [`CONTRIBUTING.md`](file:///e:/SimpleShare/CONTRIBUTING.md), [`CODE_OF_CONDUCT.md`](file:///e:/SimpleShare/CODE_OF_CONDUCT.md), and [`ENTERPRISE_GITHUB_SETUP.md`](file:///e:/SimpleShare/ENTERPRISE_GITHUB_SETUP.md) before opening issues or pull requests.

---

## 12. License

Licensed under the **Apache License, Version 2.0**. See [`LICENSE`](file:///e:/SimpleShare/LICENSE) for the full license text.
