# SimpleShare — iOS & iPadOS Browser Test Report (Mobile Safari)

## Scope

Verifies **Android <-> iPhone / iPad** file transfers via **Mobile Safari** without an iOS App Store app or Apple Developer account.

## Automated Verification (Executed on Windows Host)

- `BrowserSecurityGuard.deriveClientLabel` verified for both iPhone and iPad User-Agents (`Safari on iOS`).
- Pure-JS incremental SHA-256 (`assets/web/js/sha256.js`) verified over plain HTTP LAN origins without requiring `window.crypto.subtle`.
- RFC 5987 `Content-Disposition` header verified for filenames with spaces and special characters.
- Responsive layout and mobile Safari CSS rules (`viewport-fit=cover`, `100dvh`, `env(safe-area-inset-*)`, `16px` input font size, `44px` touch targets, adaptive dark mode) verified in web assets.

## Physical iOS / iPadOS Test Status

- **iOS Safari (iPhone)**: **Not tested** on physical iPhone hardware in this environment.
- **iPadOS Safari (iPad)**: **Not tested** on physical iPad hardware in this environment.

## Known iOS Safari Constraints & Mitigations

1. **No `webkitdirectory` or `showDirectoryPicker`**:
   - Mitigated by hiding unsupported folder buttons on iOS/iPadOS and surfacing both **Select Files** (Files app / iCloud Drive) and **Photos & Videos** (Photo Library) pickers.
2. **Duplicate `image.jpg` Names from Photo Library**:
   - Mitigated in `assets/web/js/transfers.js` by disambiguating duplicate names (`image (2).jpg`) instead of dropping them.
3. **Multiple Automatic Downloads**:
   - iOS Safari may pause or block multiple programmatic downloads after async `await`. Every file row in the transfer list renders a direct 1-tap **Save** link (`/api/v1/web/transfers/{id}/files/{fileId}?token=...`).
4. **Background Tab Suspension**:
   - iOS Safari suspends JS execution when backgrounded or when the screen locks. SimpleShare Web displays clear guidance to keep Safari open during large transfers and requests `navigator.wakeLock` when available.

## Manual Verification Checklist for iPhone / iPad Testers

1. Scan the Android QR code with the iPhone/iPad **Camera** app and tap the `http://<android-ip>:<port>/?token=...` banner to open in **Safari**.
2. Verify no pinch-zoom occurs when tapping the 6-digit pairing input (manual IP flow) and that top/bottom bars respect notch/Dynamic Island/Home indicator safe areas in both Light and Dark mode.
3. **iPhone -> Android**: Tap **Photos & Videos**, select 3+ photos/videos, send, approve on Android, and verify all items arrive with distinct filenames.
4. **iPhone -> Android (Documents)**: Tap **Select Files**, pick a PDF/ZIP from the Files app, and verify upload progress & cancellation.
5. **Android -> iPhone**: Send a small image and a large (> 20 MB) video to iPhone Safari; confirm the video streams directly into Safari's Downloads (`Files` app → `Downloads`) without crashing the tab.
