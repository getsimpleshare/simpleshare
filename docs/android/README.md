# Android Native Implementation & Release Guide

**Application ID:** `com.simpleshare.simpleshare` ([`android/app/build.gradle.kts`](file:///e:/SimpleShare/android/app/build.gradle.kts))

## 1. Native Kotlin Modules

- [`MainActivity.kt`](file:///e:/SimpleShare/android/app/src/main/kotlin/com/simpleshare/simpleshare/MainActivity.kt):
  - `MulticastLock` acquire/release channel (`WifiManager.MulticastLock`).
  - `WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON` wake lock during active transfers.
  - Android Share Sheet ingestion (`ACTION_SEND`, `ACTION_SEND_MULTIPLE`, `simpleshare://`) bridging URIs cleanly into `SendSelectionProvider`.
- [`SafFileBridge.kt`](file:///e:/SimpleShare/android/app/src/main/kotlin/com/simpleshare/simpleshare/SafFileBridge.kt):
  - Scoped Storage Access Framework (`DocumentFile`) directory tree & file enumeration.
  - Buffered streaming reads/writes (`512 KiB` MethodChannel batching in Dart wrapper).
  - Native `MessageDigest.getInstance("SHA-256")` prefix hashing across `[0..appendOffset)` when resuming `.simpleshare.part` staging files before `"wa"` append stream creation.
  - `finalizeWriteStream` handling `FileConflictPolicy` (`rename`, `skip`, `replace`).
- `TransferForegroundService.kt`:
  - `foregroundServiceType="dataSync"` service keeping active transfers reliable with throttled progress notification and Cancel action.

## 2. Permissions & Security Config

Declared in [`AndroidManifest.xml`](file:///e:/SimpleShare/android/app/src/main/AndroidManifest.xml):
- `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE`
- `CAMERA` (`android:required="false"`, requested only for QR scanner)
- `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_DATA_SYNC`, `POST_NOTIFICATIONS`, `WAKE_LOCK`
- **No** `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE`, or `MANAGE_EXTERNAL_STORAGE`.
- [`network_security_config.xml`](file:///e:/SimpleShare/android/app/src/main/res/xml/network_security_config.xml) permits LAN cleartext HTTP for dynamic peer DHCP IPs; [`proguard-rules.pro`](file:///e:/SimpleShare/android/app/proguard-rules.pro) retains MethodChannel classes under R8.

## 3. Release Signing

Create local `android/key.properties` from [`android/key.properties.example`](file:///e:/SimpleShare/android/key.properties.example) before running:
```bash
flutter build appbundle --release
```
Physical Android 12–15 hardware verification remains pending device attachment and Android SDK license acceptance.
