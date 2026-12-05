# SimpleShare — Apple Platform Roadmap (Zero Paid Developer Account Strategy)

## Phase 1: Zero-Install Apple Support via SimpleShare Web *(Implemented)*

- **Target users:** macOS (Safari, Chrome), iPhone (iOS Safari), iPad (iPadOS Safari).
- **Cost & distribution:** \$0 Apple Developer Program fee, no App Store review, no sideloading.
- **How it works:** Android (or Windows) SimpleShare hosts the existing local HTTP + WebSocket server (`BrowserWebRouter` + `TransferManager`). Apple devices scan the QR code or enter the 6-digit pairing code in Safari/Chrome.
- **Key Safari/WebKit hardening included:**
  - RFC 5987 `Content-Disposition` for clean filename preservation on macOS/iOS Safari.
  - Zero-RAM native streaming downloads for large files (`> 16 MB` iOS / `> 64 MB` desktop).
  - Dedicated **Photos & Videos** picker + duplicate `image.jpg` filename disambiguation for iOS Photo Library.
  - Safe-area (`viewport-fit=cover`, `env(safe-area-inset-*)`), `16px` no-zoom inputs, `44px` touch targets, and adaptive Dark Mode.

## Phase 2: Physical Apple Hardware Verification *(Next)*

- Execute manual test checklists in `MAC_TRANSFER_TEST_REPORT.md` and `IOS_BROWSER_TEST_REPORT.md` on:
  - MacBook (macOS Safari + Chrome)
  - iPhone (iOS Safari)
  - iPad (iPadOS Safari)
- Validate multi-file download UX, large-video streaming (> 500 MB), and Wi-Fi hotspot / USB tethering stability.

## Phase 3: Optional Future Enhancements *(No Paid Account Required)*

- **macOS Local-Only Unsigned / Open-Source Build (Optional):** If desired later, Flutter macOS desktop builds can run locally for developer/power-user distribution outside the Mac App Store (Gatekeeper right-click Open / Homebrew Cask), while keeping **SimpleShare Web** as the zero-install default.
- **Multi-file Archive Option (Optional):** Add an optional server-side uncompressed ZIP stream endpoint for downloading 20+ small files in a single Safari click without triggering browser multi-download prompts.
- **Self-Signed / Local HTTPS Exploration:** Evaluate local-CA or ephemeral TLS options if future Apple OS releases further restrict plain LAN HTTP `ws://` or `http://` capabilities.
