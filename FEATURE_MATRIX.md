# SimpleShare — Complete Feature Matrix (Phases 1–6)

| Capability | Windows App | Android App | SimpleShare Web (Browser) | Verification Status |
|---|---|---|---|---|
| **UDP Multicast Discovery (`239.255.42.99:45454`)** | Yes | Yes (+ `MulticastLock`) | N/A (QR / Manual URL) | Live socket test (`udp_multicast_live_test.dart`) |
| **UDP Broadcast Fallback (`255.255.255.255` + Subnet)** | Yes | Yes | N/A | Code + interface unit tests |
| **Two-Way HTTP Registration (`POST /api/v1/register`)** | Yes | Yes | N/A | Tested (`phase6_features_test.dart`) |
| **Discovery Troubleshooting Sheet & Manual IP Connect** | Yes | Yes | N/A | Code + `widget_test.dart` |
| **QR Pairing & 6-Digit Fallback Code** | Yes | Yes (Camera + Manual) | Yes (QR token / 6-digit code) | E2E + Chrome/Edge DOM tests |
| **Single, Multiple, Nested Folder & Empty Dir Transfers** | Yes | Yes (SAF Tree/Doc) | Yes (Upload & Download) | E2E (`transfer_manager_e2e_test.dart`, `browser_web_e2e_test.dart`) |
| **Pause, Cancel & Byte-Offset Resume (`Range` / offset)** | Yes | Yes (SAF prefix SHA-256) | Yes (`/web/transfers/{id}/resume`) | E2E (`transfer_manager_e2e_test.dart`), Kotlin SAF reviewed |
| **Windows CNG Hardware SHA-256 (`bcrypt.dll`)** | Yes (`dart:ffi`) | Kotlin `MessageDigest` / Dart fallback | Web Crypto / fallback | Verified (`transfer_integrity_test.dart`, `benchmark`) |
| **File Conflict Resolution (`rename`, `skip`, `replace`)** | Yes | Yes (`SafFileBridge.kt`) | Unique-name staging | Tested (`phase6_features_test.dart`) |
| **Offline Text, URL Preview & Explicit Clipboard Share** | Yes (`Ctrl+V` / button) | Yes (Paste button) | Native-to-native only | Tested (`phase6_features_test.dart`) |
| **Favorites, Custom Aliases, Recents & Trust Controls** | Yes | Yes | Host session client isolation | Tested (`phase6_features_test.dart`) |
| **Android Share Sheet (`ACTION_SEND` / `_MULTIPLE`)** | N/A | Yes (Manifest + Kotlin) | N/A | Static Android code inspection (device run pending) |
| **Windows Drag-and-Drop (`desktop_drop`), Shortcuts (`Ctrl+1..5`/`F5`), Startup & Close Guard** | Yes | Android Foreground Service + WakeLock | Screen Wake Lock (`navigator.wakeLock`) | Shortcuts/guard/startup helper in codebase (`HKCU` Reg key) |
| **Localization (`en` / `hi`)** | Yes | Yes | English | Tested (`phase6_localization_test.dart`) |
| **Zero Cloud / Zero Accounts / Zero Analytics** | Enforced | Enforced | Enforced | Static inspection (`SECURITY_REVIEW_PHASE_6.md`) |
