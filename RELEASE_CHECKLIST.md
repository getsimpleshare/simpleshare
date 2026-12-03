# SimpleShare — Release Preparation Checklist (Phase 5)

**Version:** `1.0.0+1` (`pubspec.yaml`)  
**Application ID (Android):** `com.simpleshare.simpleshare`  
**Brand Identity:** Dark Emerald Squircle (`E:\SimpleShare\Logo\logo.png`)

---

## 1. Branding & Visual Assets

- [x] In-app branding (`assets/branding/simpleshare_logo.png`) updated across `HomeScreen`, `AppShell`, `SettingsScreen`, `BrowserSharingScreen`
- [x] Web favicon, Apple touch icon, and header logo (`assets/web/assets/logo.png`, `assets/web/index.html`) updated
- [x] Android launcher icons (`mipmap-mdpi` through `mipmap-xxxhdpi` `ic_launcher.png`) updated
- [x] Android launch splash screen (`mipmap-*/launch_image.png`, `drawable/launch_background.xml`, `drawable-v21/launch_background.xml`) updated
- [x] Windows desktop & taskbar icon (`windows/runner/resources/app_icon.ico`, `16–256` px multi-res ICO) updated
- [ ] Store listing screenshots & marketing banners captured from physical release builds (pending release builds on target hardware)

---

## 2. Android / Google Play Readiness

- [x] Application ID set (`com.simpleshare.simpleshare` in `android/app/build.gradle.kts`)
- [x] Minimal permissions reviewed in `android/app/src/main/AndroidManifest.xml` (`INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE`, optional `CAMERA`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_DATA_SYNC`, `POST_NOTIFICATIONS`, `WAKE_LOCK`)
- [x] Storage Access Framework used (`SafFileBridge.kt`) without `MANAGE_EXTERNAL_STORAGE` or legacy external storage permissions
- [x] Foreground service (`TransferForegroundService`) declared with `foregroundServiceType="dataSync"` + active notification & Cancel action
- [x] Explicit `network_security_config.xml` configured for dynamic LAN IPv4 peers
- [x] R8 minification & resource shrinking configured (`isMinifyEnabled = true`, `isShrinkResources = true`, `proguard-rules.pro`)
- [x] Property-based signing setup in `android/app/build.gradle.kts` (`android/key.properties` lookup — zero embedded passwords/keys)
- [ ] Accept Android SDK licenses (`flutter doctor --android-licenses`), attach signing `key.properties`, build signed `.aab` (`flutter build appbundle --release`), and test on Android 12–15 hardware
- [ ] Complete Play Console Data Safety & Privacy Policy declarations (note: zero telemetry, zero cloud collection, strictly offline LAN app; `CAMERA` used solely for local QR scanning)

---

## 3. Windows / Microsoft Store (MSIX) Readiness

- [x] Windows `Runner.rc` product metadata & `app_icon.ico` configured (`SimpleShare`, `1.0.0`, `simpleshare.exe`)
- [x] MSIX capability guidance documented (`windows/MSIX_PACKAGING.md`: `privateNetworkClientServer` only, no `internetClient`)
- [x] Local HTTP server & UDP discovery lifecycle clean start/stop on app exit
- [ ] Complete Visual Studio 2022 Desktop C++ toolchain installation on build host
- [ ] Configure real Microsoft Store publisher identity & code-signing certificate (placeholder values only — never fabricate Store publisher IDs)
- [ ] Build `flutter build windows --release` + package MSIX and verify Windows Defender Firewall private-network communication, install, and upgrade

---

## 4. Automated Quality Gates (Executed on Host)

- [x] `dart format .` — `0` formatting diffs across `113` files
- [x] `flutter analyze --no-pub` — `No issues found!`
- [x] `flutter test --no-pub -r expanded` — `48/48` tests passing (including real Chrome `158` & Edge `158` DOM verification)
- [x] `flutter test --no-pub -r expanded benchmark/transfer_benchmark_test.dart` — all baseline vs post-optimization benchmarks & parameter sweeps passed
