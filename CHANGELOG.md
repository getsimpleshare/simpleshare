# Changelog

All notable changes to **SimpleShare** are documented in this file. Format inspired by Keep a Changelog and Semantic Versioning.

## [Unreleased]

### Added
- Enterprise GitHub repository documentation (`README.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `SECURITY.md`, `docs/`, `.github/` CI workflows, Dependabot, issue & PR templates) under Apache License 2.0.

## [1.0.0+1] — Phase 7: Production Launch Readiness, Website & Final QA
### Added
- Standalone React + TypeScript + Vite promotional website (`website/`) with `/`, `/about`, `/privacy` (DPDPA 2023-ready legal draft), and `/terms`.
- Live Chrome capture of SimpleShare Web (`website/public/screenshots/simpleshare-web-live.png`).
- Release templates (`android/key.properties.example`, `windows/AppxManifest.template.xml`), `FINAL_SECURITY_AUDIT.md`, `FINAL_PERFORMANCE_REPORT.md`, `WEBSITE_DEPLOYMENT.md`, and `FINAL_RELEASE_CHECKLIST.md`.

### Fixed
- Resolved CSS compatibility (`-webkit-backdrop-filter`, separated `tokens.css` import), tightened TypeScript configs (`tsconfig.json`, `tsconfig.node.json`), and fixed HTML/CSS/UI issues in SimpleShare Web (`assets/web/index.html`, `components.css`, `ui.js`).

## [0.5.0] — Phase 6: LocalSend-Inspired Improvements & Product Maturity
- Two-way HTTP peer registration fallback (`POST /api/v1/register`) and diagnostics sheet.
- Offline text, link, and explicit on-tap clipboard sharing (`64 KB` cap).
- Paired favorites, custom aliases, recent devices, opt-in trust controls, and per-offer `FileConflictPolicy` (`rename`, `skip`, `replace`).
- Android Share Sheet (`ACTION_SEND` / `ACTION_SEND_MULTIPLE`), Windows startup helper & shortcuts (`Ctrl+1..5`, `F5`), exit guard, and English/Hindi localization.
- Isolated LocalSend v2 DTO PoC (`lib/core/interop/localsend_compat_poc.dart`) and architectural comparison (`LOCALSEND_COMPARISON.md`).

## [0.4.0] — Phase 5: High-Speed Transfer Optimization & Hardening
- Windows CNG (`bcrypt.dll`) SHA-256 hardware acceleration (`dart:ffi`), Android SAF resume prefix SHA-256 (`SafFileBridge.kt`), persistent HTTP keep-alive & `addStream` backpressure, `512 KiB` buffered I/O, bounded `4`-worker concurrency, optional smart gzip compression, and Screen Wake Lock while transferring.

## [0.3.0] — Phase 4: Local Browser Sharing (SimpleShare Web)
- Embedded `LocalHttpServer` + `BrowserWebRouter` companion web app with QR single-use tokens, 6-digit access code, Host/Origin/CSRF protection, and WebSocket progress events.

## [0.2.0] — Phase 2 & 3: Pairing & Peer-to-Peer File Transfers
- QR & Manual IP pairing, `TransferManager` chunked file & nested folder streaming, `.simpleshare.part` staging, resume, and SHA-256 integrity verification.

## [0.1.0] — Phase 1: Project Foundation & Networking
- Clean Riverpod architecture, UDP multicast (`239.255.42.99:45454`) + broadcast discovery, interface classifier, and Android/Windows foundation.
