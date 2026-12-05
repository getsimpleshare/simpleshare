# SimpleShare — Mac Transfer Test Report (macOS Safari & Chrome)

## Scope

Verifies **Android <-> macOS** file transfers via **SimpleShare Web** without any Mac App Store listing, Apple Developer account, or native macOS binary.

## Automated Verification (Executed on Windows Host)

The following automated tests covering the shared server, security guard, WebSocket event sink, and Safari-compatible headers were executed against the current codebase:

- `BrowserSecurityGuard.deriveClientLabel` verified for:
  - `Safari on macOS`
  - `Chrome on macOS`
- `BrowserWebRouter` + `TransferManager` end-to-end tests (`test/browser_sharing/browser_web_e2e_test.dart`):
  - Session bootstrap via QR token & 6-digit pairing code
  - `Host` header validation, same-origin check, and `X-SimpleShare-CSRF` enforcement
  - Streaming upload (`PUT /api/v1/web/transfers/{id}/files/{fileId}`), resume offsets, and SHA-256 verification
  - Streaming download (`GET /api/v1/web/transfers/{id}/files/{fileId}?token=...`) with RFC 5987 `Content-Disposition` (`filename="My Photo (1).txt"; filename*=UTF-8''My%20Photo%20(1).txt`)
  - Real headless **Chrome** and **Edge** DOM smoke tests (`test/browser_sharing/browser_dom_smoke_test.dart`)

## Physical macOS Test Status

- **macOS Safari**: **Not tested** on physical macOS hardware in this environment (Windows build host only).
- **macOS Chrome**: **Not tested** on physical macOS hardware in this environment.

## Manual Verification Checklist for macOS Testers

1. **Start Server on Android**: Open SimpleShare on Android → **Devices** → **Web Share** (or **Home → SimpleShare Web**).
2. **Connect from Mac**:
   - Open the displayed `http://<android-ip>:<port>/?token=...` URL in **Safari** (and repeat in **Chrome**), or open `http://<android-ip>:<port>` and enter the 6-digit pairing code.
   - Verify the Android host shows `Safari on macOS` / `Chrome on macOS`.
3. **Android -> Mac Download**:
   - Send 1 small file, 1 file with spaces/parentheses in its name, 1 large file (> 100 MB), and 3+ files at once from Android to the Mac browser.
   - Confirm Safari prompts/allows multiple downloads cleanly (or tap **Save** on any paused item in the transfer list) and preserves exact filenames without `%20`.
4. **Mac -> Android Upload**:
   - Drag and drop files and a nested folder (Chrome/Safari desktop) onto **Send Files** on Mac.
   - Accept on Android, verify live upload progress bar, cancel mid-transfer on one test, and confirm SHA-256 verified files appear in Android's save folder.
