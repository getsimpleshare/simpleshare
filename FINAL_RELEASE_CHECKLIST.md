# SimpleShare — Final Release Checklist (Phase 7)

Legend: **[Implemented & Tested]** • **[Build Verified]** • **[Awaiting External Configuration]** • **[Not Yet Supported / Blocked on Host Toolchain]**

---

## 1. Core Application Quality (Tested on Host)
- [x] `dart format .` — Clean (`123` files, `0` diffs)
- [x] `flutter analyze --no-pub` — `No issues found!`
- [x] `flutter test --no-pub -r expanded` — **54/54 tests passing** (`0` failures, `0` skipped), including Chrome `158` & Edge `158` Web DOM tests, UDP multicast live test, HTTP `/register` & text-share E2E tests, file transfer/resume/checksum E2E tests, and EN/HI localization widget tests
- [x] `flutter test --no-pub -r expanded benchmark/transfer_benchmark_test.dart` — Passed (`1 GiB` loopback @ `132.01 MB/s`, `maxRss = 198.7 MB`)
- [x] Real SimpleShare Web Chrome capture ([`simpleshare-web-live.png`](file:///e:/SimpleShare/website/public/screenshots/simpleshare-web-live.png)) verified

---

## 2. Promotional Website & Legal Documentation (`website/`)
- [x] Vite + React + TypeScript build (`npm run build` in `website/`) passed (`dist/` cleanly bundled, `204.86 kB` JS / `62.52 kB` gzip)
- [x] Real Chrome headless route & static-asset check passed across Desktop (`1280x800`), Tablet (`820x900`), and Mobile (`390x844`) for `/`, `/about`, `/privacy`, and `/terms`
- [x] Security headers (`website/public/_headers`), `robots.txt`, `sitemap.xml`, and `.env.example` created
- [ ] Replace bracketed legal placeholders (`[Legal entity or publisher name]`, `[Contact email]`, `[Effective date]`, `[Jurisdiction]`) in [`PRIVACY_POLICY.md`](file:///e:/SimpleShare/PRIVACY_POLICY.md), [`TERMS_AND_CONDITIONS.md`](file:///e:/SimpleShare/TERMS_AND_CONDITIONS.md), `PrivacyPolicy.tsx`, and `Terms.tsx`, and complete legal review
- [ ] Provision production domain (`VITE_SITE_URL`), HTTPS hosting, and verified download links before deployment

---

## 3. Android Production Release (`com.simpleshare.simpleshare`, `1.0.0+1`)
- [x] App name (`SimpleShare`), mipmap launcher & splash icons, SAF permissions, foreground `dataSync` service, R8 rules (`proguard-rules.pro`), and network security config configured
- [x] `flutter build appbundle --release` — **Built cleanly** at `build\app\outputs\bundle\release\app-release.aab` (`55.6 MB`, icons tree-shaken `99.2%`)
- [ ] Provision production release keystore & local `android/key.properties` (see [`android/key.properties.example`](file:///e:/SimpleShare/android/key.properties.example)) and accept Android SDK licenses (`flutter doctor --android-licenses`)
- [ ] Test signed `.aab` / `.apk` on physical Android 12–15 hardware (SAF folder picker, Share Sheet, Wi-Fi/hotspot/USB tethering to Windows)
- [ ] Complete Google Play Console Data Safety form (declare zero third-party collection/cloud sharing; optional `CAMERA` for local QR scanning; public Privacy Policy URL hosted) and upload Play screenshots

---

## 4. Windows Production Release (`simpleshare.exe`, `1.0.0`)
- [x] Product metadata (`Runner.rc`), multi-res `app_icon.ico`, MSIX capability template ([`AppxManifest.template.xml`](file:///e:/SimpleShare/windows/AppxManifest.template.xml)), startup helper, shortcuts, and exit guard implemented
- [ ] **Blocked on Host Toolchain:** Install Visual Studio 2022 Desktop development with C++ workload (`flutter build windows --release` currently exits `1`: `Unable to find suitable Visual Studio toolchain`)
- [ ] Replace `[Publisher Placeholder]` values and provision Windows code-signing certificate for MSIX packaging ([`windows/MSIX_PACKAGING.md`](file:///e:/SimpleShare/windows/MSIX_PACKAGING.md))
- [ ] Verify packaged MSIX install/upgrade/uninstall and Windows Defender Firewall Private-network behavior on clean Windows 10/11 hardware
