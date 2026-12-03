# SimpleShare — Release Notes (`v1.0.0+1`)

**Version:** `1.0.0+1` (`pubspec.yaml`)  
**Android Package:** `com.simpleshare.simpleshare`  
**Windows Binary Name:** `simpleshare.exe`

---

## What’s Included in `v1.0.0+1`

### Core P2P Transfers & Architecture
- Direct offline LAN transfers across Android, Windows, and Chrome/Edge via **SimpleShare Web** — zero cloud storage, accounts, or internet dependencies.
- High-throughput HTTP streaming (`TransferManager`, `TransferHttpClient`) with persistent connection pools, `512 KiB` buffered disk/SAF I/O, bounded 4-worker concurrency, byte-offset resume, and atomic `.simpleshare.part` promotion.
- Hardware-accelerated Windows CNG SHA-256 (`bcrypt.dll`) and native Kotlin Android SAF prefix SHA-256 (`SafFileBridge.kt`) verification.
- Optional user-enabled gzip compression for eligible text/code/JSON payloads (`SmartCompressionPolicy`).
- Active-transfer Screen Wake Lock (`ScreenWakeLockManager`) across Android (`FLAG_KEEP_SCREEN_ON`), Windows (`SetThreadExecutionState`), and browsers (`navigator.wakeLock`).

### Discovery, Pairing & Everyday Features
- Multi-layer LAN discovery: UDP multicast (`239.255.42.99:45454`), subnet broadcast, and two-way HTTP peer registration fallback (`POST /api/v1/register`) with an in-app troubleshooting dialog.
- QR code pairing (`qr_flutter` / `mobile_scanner`) + Manual IP fallback + embedded **SimpleShare Web** companion (`bootstrapToken` QR URL + 6-digit fallback code + WebSocket live progress).
- Offline text & URL sharing (`64 KB` cap) with explicit receiver consent and explicit on-tap clipboard paste (`SendScreen`).
- Paired device Favorites, custom aliases, Recent devices list, explicit opt-in fast-accept controls, and per-offer `FileConflictPolicy` (`rename`, `skip`, `replace`).
- Android Share Sheet (`ACTION_SEND`, `ACTION_SEND_MULTIPLE`) and `simpleshare://` integration.
- Windows NavigationRail desktop layout, File Explorer drag-and-drop (`desktop_drop`), keyboard shortcuts (`Ctrl+1..5`, `F5`), optional user-scoped Windows startup toggle, and active-transfer exit guard.
- English (`en`) and Hindi (`hi`) localization selectable in Settings.

---

## Known Limitations & Pre-Distribution Notes
- **LAN HTTP Transport:** Local transfers use private LAN HTTP without TLS encryption; connect only over trusted private Wi-Fi, hotspot, or USB tethering networks.
- **Build & Device Status:**
  - Android release AAB built cleanly (`build\app\outputs\bundle\release\app-release.aab`, `55.6 MB`) using debug fallback signing; production keystore signing (`android/key.properties`) and Play Console Data Safety submission remain pending.
  - Windows `flutter build windows --release` and MSIX packaging require a complete Visual Studio 2022 Desktop C++ toolchain and Publisher signing certificate.
  - Multi-device physical RF hardware validation awaits Android device attachment.
