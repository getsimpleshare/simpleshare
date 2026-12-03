# SimpleShare — Global Design System

Implemented across [`app_colors.dart`](file:///e:/SimpleShare/lib/app/theme/app_colors.dart), [`app_spacing.dart`](file:///e:/SimpleShare/lib/app/theme/app_spacing.dart), [`app_theme.dart`](file:///e:/SimpleShare/lib/app/theme/app_theme.dart), [`app_surface.dart`](file:///e:/SimpleShare/lib/shared/widgets/app_surface.dart), [`section_header.dart`](file:///e:/SimpleShare/lib/shared/widgets/section_header.dart), [`status_pill.dart`](file:///e:/SimpleShare/lib/shared/widgets/status_pill.dart), and [`session_status_ui.dart`](file:///e:/SimpleShare/lib/shared/utils/session_status_ui.dart).

---

## 1. Brand Color Tokens (`AppColors`)

| Token | Hex | Usage |
|---|---|---|
| `deepForest` | `#06452D` | Selected labels, mint-container foregrounds, SnackBars |
| `primary` | `#087A46` | Primary buttons, active navigation icons, primary Send tile |
| `emerald` | `#0DAA65` | Accent emerald highlights |
| `softMint` | `#E7F5ED` | Active nav indicator, selected rows, badge backgrounds |
| `background` | `#F8FAF8` | Scaffold & page canvas |
| `surface` | `#FFFFFF` | Cards, surfaces, navigation chrome, inputs |
| `surfaceSubtle` | `#F1F6F3` | Neutral pills and secondary surface buttons |
| `textPrimary` | `#17251D` | Headings and primary values |
| `textSecondary` | `#718078` | Subtitles, metadata, inactive icons |
| `border` | `#E5EBE6` | Subtle `1 px` dividers and card strokes |
| `borderStrong` | `#CFD9D2` | Outlined buttons, inputs, emphasized banners |
| `success` / `warning` / `error` | `#15945A` / `#D99A32` / `#D94B4B` | Semantic status states only |

Zero blue primary colors, zero decorative glassmorphism, and zero excessive gradients.

---

## 2. Spacing, Radii & Breakpoints (`AppSpacing`)

- **4/8-pt Spacing Scale:** `xxs = 4`, `xs = 8`, `sm = 12`, `md = 16`, `lg = 20`, `xl = 24`.
- **Corner Radii:** `radiusSm = 8` (buttons, inputs, chips), `radiusMd = 12` (surfaces, cards, tiles), `radiusLg = 14` (dialogs).
- **Responsive Shell Breakpoint:** `desktopBreakpoint = 760` (`NavigationBar` `height: 64` below `760 px`; slim `NavigationRail` `minWidth: 72` at `>= 760 px`).
- **Max Content Widths:** `maxContentWidth = 920` (Home, Receive, Devices, History, Settings) and `maxSendWidth = 1040` (two-pane desktop Send).

---

## 3. Typography (`AppTheme`)

Uses clean default system Sans typography matching Material 3 scaling with restrained hierarchy:
- `headlineSmall`: `20 sp`, `w700`
- `titleLarge`: `17.5 sp`, `w700`
- `titleMedium`: `15 sp`, `w600`
- `titleSmall`: `13.5 sp`, `w600`
- `bodyLarge`: `14.5 sp`
- `bodyMedium`: `13.5 sp` (secondary tone)
- `bodySmall`: `12 sp` (metadata/captions)

---

## 4. Reusable Components

- **`AppSurface`:** Single-border `1 px` container eliminating nested card-inside-card boilerplate.
- **`AppPageScrollView`:** Responsive horizontal padding (`16 px` mobile, `24 px` desktop), centered max-width wrapper, and optional `RefreshIndicator`.
- **`AppIconBadge`:** Standardized `34–40 px` mint badge for platform, file, and state icons.
- **`AppEmptyState`:** Compact friendly empty state without oversized blank vertical gaps.
- **`StatusPill` & `SessionStatusUi`:** Honest LAN status indicators (`Ready`, `Connecting`, `Offline`, `Network unavailable`) with overflow protection (`TextOverflow.ellipsis`).
- **`SectionHeader`:** Consistent title/subtitle row with flexible trailing action alignment.
