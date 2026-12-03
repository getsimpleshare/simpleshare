# SimpleShare — Privacy Policy (Master Legal Draft)

> **Legal Review Notice:** This document reflects the actual technical behavior of SimpleShare (native apps, local SimpleShare Web, and promotional website) and is prepared for alignment with applicable privacy laws including India’s **Digital Personal Data Protection Act, 2023 (DPDPA)**. Qualified legal counsel must review and replace all bracketed placeholders before public launch or app-store submission.

| Field | Details |
|---|---|
| **Publisher / Data Fiduciary** | Abhay Kushwaha // SimpleShare |
| **Contact Email** | `mauryaabhay518@gmail.com` |
| **Postal Address** | Kanpur, Uttar Pradesh |
| **Effective Date** | 15 December 2026 |
| **Last Updated Date** | 15 December 2026 |
| **Jurisdiction** | India (Courts at Kanpur Nagar, Uttar Pradesh) |

*(Synchronized public web version rendered at [`website/src/pages/PrivacyPolicy.tsx`](file:///e:/SimpleShare/website/src/pages/PrivacyPolicy.tsx) under `/privacy`.)*

---

## 1. Introduction
This Privacy Policy explains how **SimpleShare** (the Android and Windows offline file-sharing application, including its locally hosted **SimpleShare Web** companion) and the public **SimpleShare promotional website** process technical and device data.

## 2. Scope of the Policy
This policy covers two separate components: (a) the **SimpleShare Application** executing offline on your Android and Windows devices over local networks, and (b) the separate **SimpleShare Promotional Website** served publicly online.

## 3. Information Processed by the Application
SimpleShare does not use user accounts, cloud storage, remote signaling servers, ads, or analytics SDKs. Operational data stays on your devices or passes strictly between peer devices you connect on the same reachable local network.

## 4. Device Discovery Information
During local discovery (`239.255.42.99:45454` UDP multicast, subnet broadcast, and optional `POST /api/v1/register` HTTP probing), SimpleShare exchanges your device’s alias, randomly generated local device UUID, platform type, HTTP listening port, and protocol capability tags on the local subnet.

## 5. File Transfer Information
When transferring files, folders, or text/URL snippets, SimpleShare sends manifest entries (transfer ID, relative path, file size, MIME type, SHA-256 checksums, sender device name) and raw file/text bytes directly to the recipient device you chose. Clipboard content is accessed only when you tap **Paste Clipboard**.

## 6. Local Device Identity
Your local device ID, alias, default save folder, and settings persist locally via `shared_preferences` (`TransferSettings`) and can be edited or reset at any time.

## 7. Temporary Pairing Information
QR pairing, manual pairing, and transfer offers create short-lived cryptographic tokens (`Random.secure()`) stored in memory and cleared on expiration, decline, cancellation, or completion. Saved paired peer profiles (device ID, alias, platform, last IP/port, favorite flag, trust settings) persist locally until you forget the peer.

## 8. Browser-Sharing Sessions (`SimpleShare Web`)
When Browser Sharing is active, the host app generates single-use QR bootstrap tokens, a 6-digit fallback code, bearer `clientToken`, and `csrfToken`. Connected browsers retain session credentials only in `sessionStorage` until tab close, disconnect, session expiration, or stopping Browser Sharing.

## 9. Transfer History
Completed, declined, cancelled, or failed transfer summaries (file names, counts, total sizes, timestamps, direction, peer name) are stored locally on-device (`TransferHistoryRepository`) and can be deleted anytime inside the app.

## 10. File Storage and Destination Selection
Incoming files write to `.simpleshare.part` staging files inside your chosen folder (Android SAF folder or Windows local/Downloads directory) and promote only after size and SHA-256 verification pass. Failed/cancelled staging files are removed immediately, and stale staging files older than 6 hours are pruned automatically.

## 11. Network Information
SimpleShare inspects active local network adapters (local IPv4, subnet mask, adapter type) solely to bind the local HTTP server and discover peers on the same subnet.

## 12. Permissions Used by Android and Windows
- **Android (`AndroidManifest.xml`):** `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE`, `CAMERA` (strictly for optional QR code scanning), `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_DATA_SYNC`, `POST_NOTIFICATIONS`, and `WAKE_LOCK`. Storage uses Android Storage Access Framework (`SafFileBridge.kt`) without `READ/WRITE/MANAGE_EXTERNAL_STORAGE`.
- **Windows:** Designed for local Private network communication (`privateNetworkClientServer` only in [`AppxManifest.template.xml`](file:///e:/SimpleShare/windows/AppxManifest.template.xml), no `internetClient`), optional per-user HKCU Run startup when explicitly toggled, and user-chosen filesystem paths.

## 13. Website Access and Server Logs
When visiting the public promotional website (`website/`), the configured static hosting provider may record standard HTTP request logs (IP address, timestamp, requested path, user agent, referrer) needed for hosting delivery and abuse prevention.

## 14. Cookies and Analytics
No analytics SDKs, advertising trackers, or marketing cookies are embedded in the SimpleShare native application or local SimpleShare Web tool. On the public promotional website (`website/`), **Vercel Web Analytics** and **Vercel Speed Insights** measure aggregate, cookie-free page traffic and Core Web Vitals performance metrics alongside a static Google Search Console verification meta tag. Refer to Vercel's documentation for hosting-level operational tokens.

## 15. Third-Party Services and Dependencies
- **App Packages (`pubspec.yaml`):** Flutter SDK, `flutter_localizations`, `flutter_riverpod`, `shared_preferences`, `qr_flutter`, `mobile_scanner`, `crypto`, `path`, `file_picker`, `desktop_drop`.
- **Website Packages (`website/package.json`):** `react`, `react-dom`, `@vercel/analytics`, `@vercel/speed-insights`.
- **App Stores / Web Host:** Vercel (promotional website hosting & insights) and, when published, Google Play, Microsoft Store, and GitHub Releases operate under their own privacy notices.

## 16. Data Sharing and Disclosure
SimpleShare does not sell, rent, or transmit personal data to third parties. Application data is exchanged solely with peer devices or local browsers you authorize.

## 17. Data Retention
Local app records persist only on-device until cleared or uninstalled. Website hosting logs are retained per your web host’s log retention policy.

## 18. Security Measures
SimpleShare enforces receiver approval dialogs, scoped random tokens, constant-time token equality checks, Web `Host`/`Origin`/`X-SimpleShare-CSRF` guards, symlink-safe path traversal validation, and SHA-256 verification. Current LAN transfers run over unencrypted HTTP for zero-cert browser compatibility, so only use SimpleShare on trusted local networks.

## 19. Children’s Privacy
SimpleShare does not knowingly collect personal data from children or individuals under 18 years of age under DPDPA 2023.

## 20. User Rights and Data Deletion (Including DPDPA 2023)
You control all local app data on your devices directly (edit alias, clear history, forget peers, uninstall). Where India’s Digital Personal Data Protection Act, 2023 or applicable laws grant rights of access, correction, erasure, or grievance redressal for promotional website or support records, contact `mauryaabhay518@gmail.com`.

## 21. International Use
Local file transfers never leave your LAN. Public promotional website and store access depend on where hosting and store servers reside.

## 22. Changes to This Policy
Updates will be published on `/privacy` and reflected in the `Last Updated Date` above.

## 23. Contact Information
- Publisher: Abhay Kushwaha // SimpleShare
- Email: `mauryaabhay518@gmail.com`
- Address: Kanpur, Uttar Pradesh
