# SimpleShare — Phase 1 Report

**Tagline:** Share freely. Connect directly.  
**Flutter SDK:** 3.41.2 (stable) • **Dart SDK:** 3.11.0  
**Targets Configured:** Android (`com.simpleshare.simpleshare`) & Windows (`simpleshare`)

---

## 1. Implemented Modules

### Application Shell & Theme (`lib/app/`, `lib/shared/`)
- **Adaptive Navigation (`lib/app/router.dart`, `lib/app/app.dart`)**: Uses `NavigationRail` on wide layouts (`>= 760px`) and `NavigationBar` on compact mobile layouts, hosting **Home**, **Send**, **Receive**, and **Settings**.
- **Design System (`lib/app/theme/app_colors.dart`, `lib/app/theme/app_theme.dart`)**: Clean light Material 3 theme (`#F7F9FC` background, `#FFFFFF` cards with `1px` `#DCE5F2` borders, `#0B1B3A` navy typography, `#0052FF` primary blue, `#00B8FF` cyan accent) matching the replaceable logo at `assets/branding/simpleshare_logo.png`.
- **Screens**:
  - `HomeScreen` (`lib/features/home/home_screen.dart`): Branded header, live LAN status pill, local device identity & connection card, prominent Send/Receive actions, and live Nearby Devices list with an honest empty state.
  - `SendScreen` (`lib/features/sending/send_screen.dart`): Live recipient list ready for Phase 2 file selection & transfer wiring.
  - `ReceiveScreen` (`lib/features/receiving/receive_screen.dart`): Displays local HTTP server status, port, copyable local IPv4 URLs, and active Phase 1 REST endpoints.
  - `SettingsScreen` (`lib/features/settings/settings_screen.dart`): Editable device display name, copyable device ID, protocol/capabilities info, networking start/stop controls, Android `MulticastLock` status, and detected IPv4 interfaces.

### Device Identity (`lib/features/devices/`)
- `DeviceIdentityRepository` (`lib/features/devices/device_identity_repository.dart`): Generates and persists a unique RFC 4122 v4 UUID (`UuidGenerator`) via `SharedPreferences`, derives a sensible default hostname-based display name, identifies `DevicePlatform` (`android` / `windows`), advertises `protocolVersion: 1` and default capabilities (`file-transfer`, `folder-transfer`, `browser-sharing`), and supports editing/persisting the display name.
- `DeviceIdentityNotifier` (`lib/features/devices/device_identity_provider.dart`): Exposes async state and immediately broadcasts a `HELLO` packet when the device is renamed.

### Network Interface Detection (`lib/core/networking/`, `lib/core/security/`)
- `NetworkInterfaceService` (`lib/core/networking/network_interface_service.dart`): Enumerates IPv4 interfaces via `dart:io`, filters out loopback/link-local/unspecified addresses (`LocalNetworkPolicy`), classifies Wi-Fi, Ethernet, Hotspot/USB tethering, and Virtual/VPN adapters without assuming Wi-Fi is active, and handles `SocketException` gracefully.

### UDP Multicast Discovery (`lib/core/networking/`, `lib/features/discovery/`)
- `DiscoveryPacket` (`lib/core/networking/discovery_packet.dart`): Serializes and strictly validates `HELLO` JSON payloads (`type`, `protocolVersion`, `deviceId`, `deviceName`, `platform`, `httpPort`, `capabilities`) and discards malformed packets.
- `DiscoveryTransport` & `UdpMulticastTransport` (`lib/core/networking/discovery_transport.dart`, `lib/core/networking/udp_multicast_transport.dart`): Modular transport abstraction + `RawDatagramSocket` implementation configured for `239.255.42.99:45454`, TTL `1`, platform-safe `reusePort` handling (`false` on Windows, enabled where supported), joining multicast across usable IPv4 interfaces. Designed so UDP broadcast fallback and manual-IP/QR discovery can plug in cleanly later.
- `DiscoveryService` (`lib/features/discovery/discovery_service.dart`): Sends `HELLO` heartbeats every 3s, prunes stale devices after 15s, filters out local `deviceId`, derives peer IP strictly from the incoming UDP datagram source address, and exposes `devicesStream` to Riverpod (`discoveredDevicesProvider`).

### Local HTTP Server Foundation (`lib/core/networking/`)
- `LocalHttpServer` (`lib/core/networking/local_http_server.dart`): Lifecycle manager for `dart:io` `HttpServer`, binding preferred port `45821` with automatic fallback to an OS-assigned ephemeral port (`0`), plus clean shutdown.
- `LocalHttpRouter` (`lib/core/networking/local_http_router.dart`): Separate request router implementing:
  - `GET /api/v1/health` -> JSON server status, protocol version, bound port, and UTC timestamp.
  - `GET /api/v1/device` -> JSON public discovery metadata.
  - Clean `404`, `405`, and `500` JSON responses.

### Platform Integration (`android/`, `windows/`, `lib/core/platform/`)
- **Android**:
  - `android/app/src/main/AndroidManifest.xml`: Label set to `SimpleShare`; added `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, and `CHANGE_WIFI_MULTICAST_STATE`.
  - `android/app/src/main/kotlin/com/simpleshare/simpleshare/MainActivity.kt` & `lib/core/platform/android_multicast_lock.dart`: Kotlin `MethodChannel("com.simpleshare/network_platform")` implementing `acquireMulticastLock`, `releaseMulticastLock`, and `isMulticastLockHeld`, with cleanup in `onDestroy()` and Flutter `AppLifecycleListener` integration in `SimpleShareApp` so the lock is released when backgrounded.
- **Windows**:
  - `windows/runner/main.cpp` & `windows/runner/Runner.rc`: Updated window title and product metadata to `SimpleShare`.
  - `windows/MSIX_PACKAGING.md`: Documented required `privateNetworkClientServer` capability (without `internetClient`) and Windows Firewall guidance.

### Future Architecture Seams (Phase 2+ Ready)
- `lib/core/files/file_storage_contract.dart`: `FileDescriptor` and `FileStreamAdapter` interface supporting both desktop filesystem paths and Android Storage Access Framework (SAF) URIs.
- `lib/core/security/local_network_policy.dart`: `RequestAuthorizer` interface reserved for Phase 2+ pairing/session tokens.
- `lib/features/browser_sharing/browser_sharing_contract.dart` & `lib/features/history/transfer_history_contract.dart`: Clean placeholder contracts.

---

## 2. Project Folder Structure

```text
lib/
├── main.dart
├── app/
│   ├── app.dart
│   ├── router.dart
│   ├── providers/
│   │   └── core_providers.dart
│   └── theme/
│       ├── app_colors.dart
│       └── app_theme.dart
├── core/
│   ├── constants/
│   │   ├── app_constants.dart
│   │   └── network_constants.dart
│   ├── files/
│   │   └── file_storage_contract.dart
│   ├── networking/
│   │   ├── discovery_packet.dart
│   │   ├── discovery_transport.dart
│   │   ├── local_http_router.dart
│   │   ├── local_http_server.dart
│   │   ├── network_interface_service.dart
│   │   └── udp_multicast_transport.dart
│   ├── platform/
│   │   ├── android_multicast_lock.dart
│   │   └── platform_info.dart
│   ├── security/
│   │   └── local_network_policy.dart
│   └── utils/
│       ├── app_logger.dart
│       └── uuid_generator.dart
├── features/
│   ├── browser_sharing/
│   │   └── browser_sharing_contract.dart
│   ├── devices/
│   │   ├── device_identity_provider.dart
│   │   ├── device_identity_repository.dart
│   │   └── edit_device_name_dialog.dart
│   ├── discovery/
│   │   ├── discovery_provider.dart
│   │   └── discovery_service.dart
│   ├── history/
│   │   └── transfer_history_contract.dart
│   ├── home/
│   │   └── home_screen.dart
│   ├── receiving/
│   │   └── receive_screen.dart
│   ├── sending/
│   │   └── send_screen.dart
│   └── settings/
│       └── settings_screen.dart
└── shared/
    ├── extensions/
    │   └── device_platform_ui.dart
    ├── models/
    │   ├── device_identity.dart
    │   ├── device_platform.dart
    │   ├── discovered_device.dart
    │   └── network_interface_info.dart
    └── widgets/
        ├── brand_logo.dart
        ├── section_header.dart
        └── status_pill.dart

assets/
├── branding/
│   └── simpleshare_logo.png
└── web/
    └── .gitkeep

test/
├── widget_test.dart
├── discovery/
│   ├── device_identity_test.dart
│   ├── discovery_packet_test.dart
│   ├── discovery_service_test.dart
│   └── udp_multicast_live_test.dart
├── networking/
│   ├── local_http_server_test.dart
│   └── network_interface_service_test.dart
├── security/
│   └── local_network_policy_test.dart
└── transfer/
    └── file_storage_contract_test.dart
```

---

## 3. Dependencies Added

- `flutter_riverpod: ^3.3.2` — Riverpod 3 state management and dependency wiring.
- `shared_preferences: ^2.5.6` — Persistent local storage for `deviceId` and editable `deviceName`.

---

## 4. Commands Used

```powershell
flutter doctor
flutter create --project-name simpleshare --org com.simpleshare --platforms=android,windows .
flutter pub add flutter_riverpod shared_preferences
flutter pub get
flutter analyze --no-pub
flutter test --no-pub -r expanded
```

To run the application once native toolchains are ready on a target machine:

```powershell
# Windows desktop
flutter run -d windows

# Android device / emulator
flutter run -d android
```

---

## 5. Tests Performed & Results

- `flutter analyze --no-pub`: **Passed** (`No issues found!`).
- `flutter test --no-pub -r expanded`: **18/18 tests passed**:
  - `test/discovery/device_identity_test.dart` (3 tests): persistent UUID generation, hostname fallback, display name updates & blank rejection.
  - `test/discovery/discovery_packet_test.dart` (3 tests): `HELLO` round-trip, malformed/non-UTF8 rejection, invalid field rejection.
  - `test/discovery/discovery_service_test.dart` (1 test): lock acquisition/release, `HELLO` broadcast, self-filtering, source IP attribution (ignoring spoofed payload IP), and 15s stale peer pruning.
  - `test/discovery/udp_multicast_live_test.dart` (1 test): verified two live `LocalHttpServer` + `UdpMulticastTransport` + `DiscoveryService` instances on `WiFi:192.168.1.12` discovering each other over `239.255.42.99:45454` and serving `GET /api/v1/health` (`200 OK`).
  - `test/networking/local_http_server_test.dart` (4 tests): `/api/v1/health`, `/api/v1/device`, `405`/`404` handling, and automatic ephemeral port fallback when `preferredPort` is busy.
  - `test/networking/network_interface_service_test.dart` (2 tests): adapter classification (Wi-Fi, hotspot/USB, Ethernet, virtual/VPN) and graceful `SocketException` handling.
  - `test/security/local_network_policy_test.dart` (2 tests): usable IPv4 and private/CGNAT subnet validation.
  - `test/transfer/file_storage_contract_test.dart` (1 test): `FileDescriptor` contract metadata.
  - `test/widget_test.dart` (1 test): `SimpleShareApp` shell rendering branding, Send/Receive actions, and empty Nearby Devices state.

---

## 6. Known Limitations (Environment & Phase 1 Scope)

1. **Windows Desktop Build Toolchain**: `flutter doctor` and `flutter build windows --debug --no-pub` reported `Visual Studio Build Tools 2022 17.14.23` is incomplete (`Unable to find suitable Visual Studio toolchain`), so compiling/launching the native Windows `.exe` was not possible on this host.
2. **Android Build & Device Testing**: `flutter doctor` reported unaccepted Android SDK licenses and no connected Android device or emulator; `flutter build apk --debug` was interrupted before finishing, so Android Gradle APK compilation and physical Android `MulticastLock` / two-device discovery over Wi-Fi/hotspot were not executed on-device in this session.
3. **Phase 1 Scope**: File picking, receiver approval prompts, disk/SAF streaming, SHA-256 verification, transfer history persistence, UDP broadcast fallback, QR/manual-IP pairing, and browser sharing UI are intentionally deferred to subsequent phases.

---

## 7. Remaining Work for Phase 2

1. Implement transfer session models, receiver approval workflow, and temporary pairing/session authorization tokens (`RequestAuthorizer`).
2. Add file/folder selection (desktop file picker + Android Storage Access Framework `FileStreamAdapter`) and streaming HTTP upload/download endpoints on `LocalHttpServer`.
3. Add SHA-256 integrity verification, real-time progress tracking, cancellation, and local transfer history storage.
4. Add UDP broadcast fallback and manual-IP / QR pairing alongside `UdpMulticastTransport` for networks/hotspots that block multicast.
5. Verify Android APK build, Windows executable launch (after completing VS C++ Desktop Build Tools), and real Android ↔ Windows LAN/hotspot transfer testing.
