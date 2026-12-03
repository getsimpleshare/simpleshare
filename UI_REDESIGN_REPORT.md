# SimpleShare — UI/UX Redesign Report

**Scope:** Design system foundation, adaptive shell (`AppShell`), **Home**, **Send**, and cross-app alignment across **Receive**, **Devices Hub**, **Nearby Devices**, **Paired Devices**, **History**, and **Settings**.

---

## 1. Problems Addressed

1. **Oversized cards & vertical sprawl:** Replaced `20–36 px` inner padding and nested bordered boxes with compact `14 px` `AppSurface` containers and a tight 4/8-pt spacing scale (`AppSpacing`).
2. **Competing Home actions & oversized identity card:** Promoted **Send** (primary emerald) and **Receive** (neutral surface with live receiver status) to balanced equal-height tiles, demoted **Browser Sharing (`SimpleShare Web`)** into a compact secondary strip, and condensed **This Device** into a concise 2-row card.
3. **Inaccurate LAN badge edge cases:** Replaced `'Ready on LAN'` fallback ambiguity with `SessionStatusUi.summarizeLan` (`Ready`, `Connecting`, `Offline`, `Network unavailable`), never reporting `'Ready'` when `interfaces` is empty or the local HTTP server is offline.
4. **Fragmented Send workflow:** Upgraded [`send_screen.dart`](file:///e:/SimpleShare/lib/features/sending/send_screen.dart) to a clear two-step layout (**`1. Select what to share`** + **`2. Choose recipient`**) paired with a persistent **`_PrimarySendBar`** displaying item count, byte size, recipient name, and approval reminder—disabled until both content and recipient are selected.
5. **Inconsistent sibling screens:** Updated [`receive_screen.dart`](file:///e:/SimpleShare/lib/features/receiving/receive_screen.dart), [`devices_hub_screen.dart`](file:///e:/SimpleShare/lib/features/devices/presentation/devices_hub_screen.dart), [`nearby_devices_screen.dart`](file:///e:/SimpleShare/lib/features/discovery/presentation/nearby_devices_screen.dart), [`connected_devices_screen.dart`](file:///e:/SimpleShare/lib/features/connections/presentation/connected_devices_screen.dart), [`transfer_history_screen.dart`](file:///e:/SimpleShare/lib/features/history/presentation/transfer_history_screen.dart), and [`settings_screen.dart`](file:///e:/SimpleShare/lib/features/settings/settings_screen.dart) to reuse shared tokens and surfaces.

---

## 2. Preserved Core Logic & Architecture

Zero networking, security, Riverpod, discovery, or transfer-engine behavior was altered:
- Receiver approval dialogs (`IncomingTransferListener`, `IncomingTextListener`), scoped bearer tokens, `.simpleshare.part` staging, SHA-256 verification, conflict policies, Windows CNG hashing, and Android SAF storage remain 100% intact.

---

## 3. Summary of Modified & Added Files

- **Theme & Components:** `lib/app/theme/app_spacing.dart` (new), `lib/app/theme/app_theme.dart`, `lib/shared/widgets/app_surface.dart` (new), `lib/shared/utils/session_status_ui.dart` (new), `lib/shared/widgets/section_header.dart`, `lib/shared/widgets/status_pill.dart`
- **Shell & Screens:** `lib/app/router.dart`, `lib/features/home/home_screen.dart`, `lib/features/sending/send_screen.dart`, `lib/features/receiving/receive_screen.dart`, `lib/features/devices/presentation/devices_hub_screen.dart`, `lib/features/discovery/presentation/nearby_devices_screen.dart`, `lib/features/connections/presentation/connected_devices_screen.dart`, `lib/features/history/presentation/transfer_history_screen.dart`, `lib/features/settings/settings_screen.dart`
- **Tests:** `test/widget_test.dart`
