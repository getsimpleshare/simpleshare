# SimpleShare — Phase 2 Report

**Phase:** Device Discovery, Connection & QR Pairing  
**Flutter SDK:** 3.41.2 (stable) • **Dart SDK:** 3.11.0  
**Brand Identity:** Dark Emerald (`#087A46` primary, `#06452D` deep forest, `#0DAA65` emerald, `#E7F5ED` soft mint, `#F8FAF8` light background)

---

## 1. Implemented Functionality

- **Dark Emerald Brand Theme**: Replaced all Phase 1 blue theme tokens with centralized emerald tokens in `AppColors` and `AppTheme` across every screen, dialog, bottom sheet, chip, and navigation component.
- **Adaptive Android & Windows Shell (`AppShell`)**:
  - **Android / Mobile (`< 760px`)**: Compact mobile layout with `NavigationBar`, safe area insets, modal bottom sheets for incoming connection requests, and `PopScope` Android back-button handling (returns to Home before exiting).
  - **Windows / Desktop (`>= 760px`)**: Left `NavigationRail`, constrained desktop content widths, desktop `AlertDialog`s for incoming connection requests, and webcam-free pairing workflows.
- **Screens Implemented**:
  - **Home Screen** (`HomeScreen`): SimpleShare branding, editable device name, live LAN status pill, quick Send/Receive actions, Connected Devices summary, and Nearby Devices preview with discovery shortcut.
  - **Nearby Devices Screen** (`NearbyDevicesScreen`): Live scanning indicator, Rescan action, Manual IP & QR shortcuts, platform icons, connection status badges, per-device Connect action, empty/error states, and 15-second peer expiration handling.
  - **Device Details Screen** (`DeviceDetailsScreen`): Device name, platform, live `ConnectionStatus`, connection method, local endpoint, capabilities chips, and Connect / Disconnect / Forget actions.
  - **QR Pairing Screen** (`QrPairingScreen`): Generates single-use, 3-minute expiring QR pairing codes (`qr_flutter`) with live countdown timer, Regenerate button, multi-interface IP selector, and Android scanner launch.
  - **QR Scanner Screen** (`QrScannerScreen`): Android CameraX QR scanner (`mobile_scanner`) requesting camera permission only when opened, with duplicate-scan lock, validation error feedback, and a clean desktop fallback on Windows.
  - **Incoming Connection Request UI** (`IncomingRequestListener`): Global listener displaying a modal bottom sheet (mobile) or desktop dialog (Windows) with requesting device name, platform, local IP/port, connection method, and explicit Accept / Decline buttons.
  - **Manual Connection Screen** (`ManualConnectionScreen`): Local IPv4 + port validation, optional pairing session ID/token inputs, and live Connecting / Waiting for approval / Connected / Failed / Timed out states with Cancel support.
  - **Connected Devices Screen** (`ConnectedDevicesScreen`): Lists connected and locally persisted paired devices (`PairedDevicesRepository`) with last-connected timestamp, status badge, Disconnect, Reconnect, and Forget confirmation dialog.
- **UDP Broadcast Fallback (`UdpBroadcastTransport`)**: Sends `HELLO` announcements to `255.255.255.255:45454` alongside `UdpMulticastTransport` inside `DiscoveryService` for routers/hotspots that filter multicast.
- **Central Connection State Management (`ConnectionManager`)**: Tracks `discovered`, `connecting`, `awaitingApproval`, `paired`, `connected`, `disconnected`, and `failed` states reactively via Riverpod (`connectionStateProvider`).

---

## 2. New and Modified Modules

### Modified Modules
- `pubspec.yaml` — Added `qr_flutter` (`^4.1.0`) and `mobile_scanner` (`^7.5.0`).
- `android/app/src/main/AndroidManifest.xml` — Added `CAMERA` permission (used only when opening QR Scanner) and optional camera hardware feature declaration.
- `lib/app/theme/app_colors.dart`, `lib/app/theme/app_theme.dart` — Updated to the dark emerald palette.
- `lib/app/router.dart` — Added 5-tab adaptive shell (`Home`, `Nearby`, `Pair`, `Connected`, `Settings`), `IncomingRequestListener`, and `PopScope` back handling.
- `lib/app/providers/core_providers.dart` — Wired `UdpBroadcastTransport`, `PairingSessionManager`, `PairingHttpClient`, `PairedDevicesRepository`, and `ConnectionManager`.
- `lib/core/constants/network_constants.dart` — Added pairing endpoints and handshake/QR TTL constants.
- `lib/core/networking/local_http_router.dart` — Added `POST` handlers for `/api/v1/pair`, `/api/v1/pair/confirm`, `/api/v1/pair/complete`, and `/api/v1/pair/disconnect`.
- `lib/features/home/home_screen.dart`, `lib/features/sending/send_screen.dart`, `lib/features/receiving/receive_screen.dart`, `lib/features/settings/settings_screen.dart`, `lib/shared/widgets/section_header.dart` — Updated to Phase 2 flows and emerald tokens.

### New Modules
- `lib/core/networking/udp_broadcast_transport.dart`
- `lib/features/pairing/domain/pairing_models.dart`
- `lib/features/pairing/data/pairing_token_generator.dart`
- `lib/features/pairing/data/pairing_session_manager.dart`
- `lib/features/pairing/data/pairing_http_client.dart`
- `lib/features/pairing/presentation/qr_pairing_screen.dart`
- `lib/features/pairing/presentation/qr_scanner_screen.dart`
- `lib/features/devices/domain/paired_device.dart`
- `lib/features/devices/data/paired_devices_repository.dart`
- `lib/features/devices/presentation/device_details_screen.dart`
- `lib/features/discovery/presentation/nearby_devices_screen.dart`
- `lib/features/connections/domain/connection_record.dart`
- `lib/features/connections/data/connection_manager.dart`
- `lib/features/connections/presentation/connection_provider.dart`
- `lib/features/connections/presentation/incoming_request_presenter.dart`
- `lib/features/connections/presentation/manual_connection_screen.dart`
- `lib/features/connections/presentation/connected_devices_screen.dart`
- `lib/shared/widgets/connection_status_badge.dart`

---

## 3. Dependencies Added

- `qr_flutter: ^4.1.0` — Cross-platform QR code rendering on Android and Windows.
- `mobile_scanner: ^7.5.0` — Android CameraX/ML Kit QR code scanning.

---

## 4. Pairing Protocol & Security Measures

### HTTP Handshake Endpoints
1. `POST /api/v1/pair`: Validates `protocolVersion`, non-empty `deviceId`/`deviceName`, rejects self-pairing, verifies & immediately consumes single-use QR `pairingSessionId`/`pairingToken` when `connectionMethod == "qr"`, rejects concurrent duplicate handshakes (`409 PAIRING_ALREADY_IN_PROGRESS`), creates a 60s expiring `IncomingConnectionRequest`, and returns `202 Accepted` with `handshakeId`.
2. `POST /api/v1/pair/confirm`: Awaits receiver Accept/Decline up to `confirmWaitTimeout` (returns `202 awaitingApproval` while pending, `403 PAIRING_DECLINED` if declined, `408 PAIRING_EXPIRED` if expired, or `200 OK` with a fresh single-use `approvalToken` once accepted).
3. `POST /api/v1/pair/complete`: Validates `handshakeId`, `deviceId`, and `approvalToken` using constant-time comparison (`PairingTokenGenerator.constantTimeEquals`), marks the token consumed (`409 APPROVAL_TOKEN_REPLAYED` on replay), persists `PairedDevice` metadata (without storing ephemeral tokens), and marks both peers `connected`.
4. `POST /api/v1/pair/disconnect`: Cleans up active state and transitions the peer to `disconnected`.

### Security Controls
- Tokens generated with `Random.secure()` (`192`-bit URL-safe base64 tokens).
- QR pairing sessions expire after 3 minutes and are strictly single-use (consumed on first `/api/v1/pair` validation).
- `PairingQrPayload.parse` rejects malformed JSON, unsupported protocol versions, loopback/link-local/non-usable IPv4 addresses (`LocalNetworkPolicy.isUsableIpv4`), invalid ports, expired timestamps, and self-device QR payloads.
- Explicit user approval is required before any connection completes; UDP discovery alone never marks a device trusted or connected.
- `PairedDevicesRepository` stores peer metadata only — temporary pairing/approval tokens are never persisted.

---

## 5. Verification & Test Results

- `flutter pub get`: **Passed**.
- `dart format .`: **Passed**.
- `flutter analyze --no-pub`: **Passed** (`No issues found!`).
- `flutter test --no-pub -r expanded`: **27/27 tests passed**:
  - `test/pairing/qr_payload_test.dart` (2 tests): QR payload encoding/decoding and invalid/expired/self/bad-IP/port rejection.
  - `test/pairing/pairing_session_manager_test.dart` (2 tests): single-use QR token enforcement, QR expiration, simultaneous pairing conflict (`409`), and approval token replay prevention.
  - `test/connections/connection_manager_test.dart` (2 tests): manual IP/port validation, simultaneous outbound attempt guard, and `connecting -> awaitingApproval -> connected -> disconnected -> forgotten` transitions.
  - `test/connections/connection_handshake_e2e_test.dart` (1 test): full real `LocalHttpServer` + `PairingHttpClient` handshake for both receiver acceptance (connecting & persisting both peers) and receiver rejection (`PairingErrorKind.declined`).
  - `test/discovery/device_identity_test.dart` (3 tests), `test/discovery/discovery_packet_test.dart` (3 tests), `test/discovery/discovery_service_test.dart` (1 test covering self-filter, duplicate-device filtering, source IP attribution, and 15s timeout pruning), `test/discovery/udp_multicast_live_test.dart` (1 test verifying live two-instance UDP multicast discovery & HTTP `/api/v1/health`).
  - `test/networking/local_http_server_test.dart` (4 tests), `test/networking/network_interface_service_test.dart` (2 tests), `test/security/local_network_policy_test.dart` (2 tests), `test/transfer/file_storage_contract_test.dart` (1 test).
  - `test/widget_test.dart` (3 tests): responsive layout verification at mobile (`390x844` -> `NavigationBar`), tablet (`768x1024` -> `NavigationRail`), and desktop (`1280x800` -> `NavigationRail`).

---

## 6. Known Limitations

1. **Windows Executable Build**: `Visual Studio Build Tools 2022 17.14.23` on this machine is incomplete (`Unable to find suitable Visual Studio toolchain`), so compiling and launching the native Windows `.exe` was not possible here.
2. **Android APK Build & Physical Device Testing**: `flutter doctor` reported unaccepted Android SDK licenses and no attached Android device or emulator on this host, so physical Android camera QR scanning, Android `MulticastLock` execution, and cross-device Android ↔ Windows LAN/hotspot tests could not be run on physical hardware in this session.

---

## 7. Remaining Work for Phase 3

1. Implement file/folder selection (desktop picker + Android Storage Access Framework `FileStreamAdapter`) and transfer session models.
2. Add authenticated HTTP streaming upload/download endpoints on `LocalHttpServer` with receiver transfer approval, SHA-256 checksum verification, progress, and cancellation.
3. Implement local browser sharing served from `LocalHttpServer` (`assets/web/`) using the shared transfer engine.
4. Persist local transfer history (`TransferHistoryEntryContract`).
5. Complete Visual Studio Build Tools & Android device testing for end-to-end Android ↔ Windows file transfers.
