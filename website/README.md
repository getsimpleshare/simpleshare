# SimpleShare Promotional Website

Public-facing informational and legal website for **SimpleShare** (*Share freely. Connect directly.*).
This static React + TypeScript + Vite site is completely separate from the embedded LAN **SimpleShare Web** file-transfer server inside the native Android and Windows apps.

## Routes
- `/` — Product homepage, features, 3-step workflow, platform downloads, interactive product showcase, and FAQ
- `/about` — Product purpose, local sharing architecture, and supported platforms
- `/privacy` — Full technical Privacy Policy (local app vs. website logs, DPDPA 2023 readiness, legal placeholders)
- `/terms` — Full Terms & Conditions with technical security and liability disclosures

## Local Development & Build

```bash
npm install
npm run dev
npm run build
npm run preview
```

## Optional Release Environment Variables
Copy `.env.example` to `.env` (never commit `.env` with private configuration):
- `VITE_SITE_URL` — Public HTTPS site URL (enables `<link rel="canonical">`)
- `VITE_ANDROID_PLAY_URL` / `VITE_ANDROID_APK_URL` — Verified Android release URLs
- `VITE_WINDOWS_STORE_URL` / `VITE_WINDOWS_MSIX_URL` — Verified Windows release URLs
- `VITE_GITHUB_URL` — Public GitHub repository URL
- `VITE_CONTACT_EMAIL` — Published support / privacy contact email
