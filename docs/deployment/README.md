# Build & Deployment Procedures

## 1. Android Play Store Bundle (`.aab`)

1. Provision production upload/release keystore outside source control.
2. Copy `android/key.properties.example` to `android/key.properties`.
3. Accept Android SDK licenses (`flutter doctor --android-licenses`).
4. Build & test signed bundle:
   ```bash
   flutter build appbundle --release
   ```
5. Complete Google Play Data Safety declarations (offline LAN app; zero cloud data collection; `CAMERA` only for optional QR scan) and link the hosted Privacy Policy URL.

## 2. Windows Release & MSIX

1. Install Visual Studio 2022 Desktop development with C++.
2. Build release output:
   ```powershell
   flutter build windows --release
   ```
3. Populate publisher identity and code-signing certificate into an MSIX manifest derived from [`windows/AppxManifest.template.xml`](file:///e:/SimpleShare/windows/AppxManifest.template.xml) (keeping `privateNetworkClientServer` only).
4. Test clean install, firewall prompt on Private network, upgrade, and uninstall.

## 3. Promotional Website (`website/`)

See [`WEBSITE_DEPLOYMENT.md`](file:///e:/SimpleShare/WEBSITE_DEPLOYMENT.md) for `npm ci && npm run build`, SPA fallback routing, TLS/security header settings, and `VITE_*` configuration before publishing `website/dist/`.
