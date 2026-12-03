# SimpleShare — Phase 3 Report

**Phase:** Complete File Sending & Receiving  
**Flutter SDK:** 3.41.2 (stable) • **Dart SDK:** 3.11.0  
**Brand Identity:** Dark Emerald (`#087A46` primary, `#06452D` deep forest, `#0DAA65` emerald, `#E7F5ED` soft mint, `#F8FAF8` neutral light background)

---

## 1. Implemented Workflows

- **Sender Workflow**:
  1. Open **Send** from the Home quick action or navigation bar/rail.
  2. Pick **Files**, **Photos & Videos**, or **Folder** (or drag-and-drop files/folders from Windows File Explorer via `desktop_drop`).
  3. Review selection summary (thumbnails for media, file icons, sizes, folder count, total size, individual item removal, clear/add).
  4. Select any discovered or connected peer and tap **Send** (with QR Pair and Manual IP shortcuts if needed).
  5. Monitor real-time transfer progress, speed, ETA, pause/resume, cancel, or retry failed files.
- **Receiver Workflow**:
  1. Keep SimpleShare open with receiving enabled on **Receive** (with destination folder management and network reachability diagnostics).
  2. Review incoming transfer requests via modal bottom sheet (mobile) or dialog (desktop) showing sender device info, file count, folder summary, total size, filenames, destination folder, and duplicate-filename conflict warnings.
  3. Explicitly **Accept** or **Decline** the transfer (no automatic acceptance of unsolicited transfers).
  4. View real-time progress and completion summary with **Open Received Folder** and **Return to Home**.
- **Local Transfer History**:
  - Records sent and received transfers (Completed, Partially Completed, Declined, Cancelled, Failed) locally in `SharedPreferences` without storing file contents.

---

## 2. UI Screens Implemented

- `SendScreen` (`lib/features/sending/send_screen.dart`): Two-pane desktop layout / stacked mobile layout with file, media, and folder pickers, Windows drag-and-drop dropzone, lazy thumbnails, and live recipient list.
- `IncomingTransferListener` (`lib/features/transfers/presentation/incoming_transfer_listener.dart`): Global receiver approval sheet/dialog with destination selection, conflict detection, and Accept/Decline actions.
- `ActiveTransferScreen` (`lib/features/transfers/presentation/active_transfer_screen.dart`): Combined live progress view (percentage, bytes transferred, real throughput speed, ETA, current file, per-file status, Pause/Resume/Cancel) and terminal completion/summary view (Open Received Folder, Retry Failed, Return to Home).
- `ReceiveScreen` (`lib/features/receiving/receive_screen.dart`): Enable/disable receiving toggle, destination folder selector, active incoming transfers list, and local IP/port reachability cards.
- `TransferHistoryScreen` (`lib/features/history/presentation/transfer_history_screen.dart`): Search, Sent/Received filters, status filters (`Completed`, `Failed`, `Cancelled`), and Clear History confirmation.
- `DevicesHubScreen` (`lib/features/devices/presentation/devices_hub_screen.dart`) & updated `HomeScreen` / `AppShell` (`lib/app/router.dart`).

---

## 3. File-System Adapters & Android Foreground Service

- **Platform-Agnostic Contracts**:
  - `FileSource` (`lib/core/files/file_source.dart`): `openRead({offset})` and lazy `loadThumbnail({maxSize})`.
  - `FileDestination` (`lib/core/files/file_destination.dart`): `.simpleshare.part` staging, `getExistingPartialSize()`, `writeStream(...)`, `finalize()`, `abort()`.
  - `FileSystemAdapter` (`lib/core/files/file_system_adapter.dart`): unified picker, directory creation, conflict check, destination opening.
- **Android Storage Access Framework (`SafFileBridge.kt`, `AndroidSafFileSystemAdapter`)**:
  - Uses `ACTION_OPEN_DOCUMENT` (multi-file & media), `ACTION_OPEN_DOCUMENT_TREE` (source folder & persistent writable destination folder via `takePersistableUriPermission`), `DocumentsContract` nested directory creation, and `ContentResolver` thumbnail loading (`loadThumbnail` / `getDocumentThumbnail`).
  - Streams large files across a bounded 256 KB chunked `MethodChannel("com.simpleshare/file_platform")` running I/O on a background thread pool — never loading entire files into RAM or a single `Uint8List`.
  - `TransferForegroundService.kt` + `AndroidTransferService` (`lib/core/platform/android_transfer_service.dart`): Android `foregroundServiceType="dataSync"` service holding a `WifiLock` only during active transfers, showing progress notification with a working **Cancel** action.
- **Windows Filesystem (`WindowsFileSystemAdapter`)**:
  - Uses `file_picker` (`pickFiles`, `pickDirectory`) and `desktop_drop` (`DropTarget`) for File Explorer drag-and-drop.
  - Recursive directory traversal uses `followLinks: false` (never follows OS symlinks), preserves empty folders, skips unreadable entries cleanly, resolves duplicate filenames as `name (1).ext`, and opens received folders via `explorer.exe`.

---

## 4. Transfer Protocol & Streaming Implementation

- **HTTP Endpoints (`LocalHttpRouter`)**:
  - `POST /api/v1/transfers/offer`: Validates offer & manifest, checks conflicts, returns `202` with `offerSecret`.
  - `GET /api/v1/transfers/{id}/status`: Authenticated by `X-Offer-Secret` or bearer token; long-polls cleanly (`?waitMs=...`) until receiver accepts/declines.
  - `POST /api/v1/transfers/{id}/accept` & `/decline`: Explicit receiver approval/rejection handlers.
  - `PUT /api/v1/transfers/{id}/files/{fileId}`: Bearer-authenticated streaming upload supporting `X-SimpleShare-Offset` resume, bounded memory, and declared-size enforcement.
  - `POST /api/v1/transfers/{id}/files/{fileId}/verify`: Verifies SHA-256 digest before calling `destination.finalize()`.
  - `POST /api/v1/transfers/{id}/resume`: Reports confirmed partial `.simpleshare.part` byte offsets per incomplete file.
  - `POST /api/v1/transfers/{id}/cancel`: Stops active streams, revokes tokens, and cleans up incomplete `.simpleshare.part` staging files.
  - `GET /api/v1/transfers/{id}/events`: Server-Sent Events (`text/event-stream`) stream ready for Phase 4 local browser sharing.
- **Bounded Concurrency**: `TransferQueue` (`lib/core/transfer/transfer_queue.dart`) bounds concurrent file uploads to `NetworkConstants.maxConcurrentFilesPerTransfer` (`2`).
- **Real Metrics**: Speed (`bytes/sec`) and ETA are computed directly from elapsed transfer time and confirmed bytes transferred.

---

## 5. Folder Transfer, Integrity, Resume & Security

- **Folder Transfers (No ZIP)**: `TransferManifest` (`lib/core/files/file_manifest.dart`) transmits explicit directory and file entries with `fileId`, forward-slash `relativePath`, `size`, `mimeType`, and `modifiedAt`, preserving nested and empty directories while skipping symlinks.
- **Path Safety**: `TransferPathValidator` rejects `..` traversal, leading slashes, drive letters (`C:`), null bytes, control characters, unsafe characters, and Windows reserved filenames (`CON`, `NUL`, etc.), verifying containment within the destination root.
- **Streaming SHA-256 (`TransferIntegrity`, `StreamingSha256Sink`)**: Incremental `crypto` SHA-256 calculation (`O(1)` memory) on both sender and receiver; mismatches trigger `422 CHECKSUM_MISMATCH` and immediate `.simpleshare.part` deletion before any file is finalized.
- **Security Controls (`TransferTokenManager`, `TransferValidator`)**:
  - `Random.secure()` per-transfer `offerSecret` and scoped `uploadToken` (issued only after receiver approval), validated via constant-time comparison.
  - Explicit receiver approval required before any bytes are accepted.
  - Duplicate transfer ID, concurrent session count (`maxConcurrentIncomingTransfers = 3`), and receiving-disabled (`503`) enforcement.
  - **Transport Security Disclosure**: Local transfers currently run over unencrypted LAN HTTP (`dart:io` `HttpServer`) with scoped application-layer authorization tokens; SimpleShare does not claim transport-layer E2E encryption on HTTP, and future TLS/certificate pinning for paired native peers remains an architectural upgrade path.

---

## 6. Verification & Test Results

- `flutter pub get`: **Passed**.
- `dart format .`: **Passed** (`98` files formatted, `0` remaining changes).
- `flutter analyze --no-pub`: **Passed** (`No issues found!`).
- `flutter test --no-pub -r expanded`: **36/36 tests passed**:
  - `test/transfer/windows_file_system_adapter_test.dart`: Nested folder traversal, empty directory preservation, Unicode filenames, and byte totals.
  - `test/transfer/transfer_manifest_test.dart`: Path traversal rejection, Windows reserved-name sanitization, manifest serialization, and duplicate `fileId` rejection.
  - `test/transfer/transfer_integrity_test.dart`: Streaming `StreamingSha256Sink` and `TransferIntegrity.computeSha256` verification.
  - `test/transfer/transfer_history_repository_test.dart`: Persistence, newest-first ordering, and clearing history.
  - `test/transfer/transfer_manager_e2e_test.dart` (4 end-to-end HTTP server-to-server tests):
    1. Multi-file + nested folder + empty folder + Unicode filename + 8 MB streamed file transfer + duplicate filename conflict resolution (`name (1).ext`).
    2. Receiver decline handling (`TransferSessionStatus.declined`) and sender cancellation cleanup.
    3. Unauthorized upload rejection (`401`), partial `.simpleshare.part` offset query (`POST /resume`), resumed streaming from offset `40000`, and SHA-256 finalization.
    4. SHA-256 mismatch rejection (`422 CHECKSUM_MISMATCH`) with `.simpleshare.part` deletion.
  - `test/widget_test.dart` (3 tests): Responsive layout checks at mobile (`390x844`), tablet (`768x1024`), and desktop (`1280x800`).
  - All Phase 1 & Phase 2 tests (25 tests across identity, discovery, UDP multicast loopback, HTTP router/server, QR payload, pairing manager, connection manager, and E2E pairing) continued to pass.

---

## 7. Known Limitations & Phase 4 Readiness

1. **Windows Executable Build**: `Visual Studio Build Tools 2022 17.14.23` on this host is incomplete (`Unable to find suitable Visual Studio toolchain`), preventing native Windows `.exe` compilation/launch here.
2. **Android APK Build & Physical Device Testing**: `flutter doctor` reported unaccepted Android SDK licenses and no attached Android device or emulator on this host, so physical Android SAF streaming, `TransferForegroundService` notifications, and live Android ↔ Windows Wi-Fi/hotspot transfers could not be executed on real devices in this session.
3. **Phase 4 Browser Mode Ready**: `TransferManager`, `TransferManifest`, `TransferValidator`, `TransferTokenManager`, `/api/v1/transfers/*`, and SSE `/events` are decoupled from Flutter UI widgets so the upcoming local web interface (`assets/web/`) can reuse the exact same transfer engine.
