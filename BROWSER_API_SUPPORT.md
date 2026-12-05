# SimpleShare Web — Browser API Support & Fallback Matrix

This reference documents which Web APIs SimpleShare Web uses on plain local LAN HTTP (`http://<lan-ip>:<port>`) and how graceful fallbacks work across Safari, Chrome, and Edge.

| Browser API | macOS Safari | macOS Chrome | iOS / iPadOS Safari | Windows Chrome / Edge | Fallback Strategy in SimpleShare Web |
|---|---|---|---|---|---|
| `XMLHttpRequest` (`PUT` + `xhr.upload.onprogress`) | Supported | Supported | Supported | Supported | Primary upload transport; allows `xhr.abort()` cancellation and byte-accurate upload progress. |
| `Blob.prototype.slice` (resumable offset retry) | Supported | Supported | Supported | Supported | Resumes partial uploads from `/api/v1/web/transfers/{id}/resume` offsets. |
| `fetch` + `ReadableStream` (`resp.body.getReader()`) | Supported | Supported | Supported | Supported | Used for streaming downloads <= threshold (`16 MB` iOS / `64 MB` desktop) or with File System Access API. |
| Native `<a download>` + `Content-Disposition: attachment` | Supported (RFC 5987) | Supported | Supported (Files app) | Supported | Used automatically for large files (`> 16 MB` iOS / `> 64 MB` desktop) to avoid JS RAM buffering; per-file **Save** link provided for multi-file Safari batches. |
| `window.showDirectoryPicker` (File System Access API) | Not supported | Secure contexts only (`localhost`, not plain LAN HTTP) | Not supported | Secure contexts only | Hidden when unavailable (`supportsDirectoryPicker()`); falls back to standard browser downloads. |
| `<input type="file" webkitdirectory>` (Folder upload) | Supported | Supported | Not supported | Supported | Hidden on iOS/iPadOS; users select multiple files or **Photos & Videos**. |
| `<input type="file" accept="image/*,video/*" multiple>` | Supported | Supported | Opens Photo Library | Supported | Shown on touch/mobile devices alongside **Select Files**; duplicate filenames disambiguated automatically. |
| `window.crypto.subtle` (Web Crypto SHA-256) | Blocked on plain HTTP LAN | Blocked on plain HTTP LAN | Blocked on plain HTTP LAN | Blocked on plain HTTP LAN | **Not used.** Replaced with pure-JS incremental `Sha256` (`assets/web/js/sha256.js`) that works over `http://192.168.x.x`. |
| `WebSocket` (`ws://` on LAN) | Supported | Supported | Supported (foreground) | Supported | Reconnects automatically on transient drops; `/status` polling backs up approval waits. |
| `navigator.wakeLock.request('screen')` | Secure contexts / partial | Secure contexts only | Partial (iOS 16.4+ secure contexts) | Secure contexts only | Best-effort `try/catch`; UI advises keeping Safari open on mobile during large transfers. |
| `env(safe-area-inset-*)` & `100dvh` | Supported | Supported | Supported (`viewport-fit=cover`) | Supported | Applied in `styles.css` and `responsive.css` for notch/Dynamic Island/Home indicator safety. |
