# System Architecture

SimpleShare is structured as a modular Flutter application using **Riverpod** (`flutter_riverpod`) for dependency wiring and state management, separating platform bridges, protocol transports, and UI presentation.

## High-Level Module Map

```text
lib/
├── app/
│   ├── app.dart                  # SimpleShareApp root, locales (en/hi), exit guard, Android Share listener
│   ├── router.dart               # AppShell (NavigationBar mobile / NavigationRail desktop) + shortcuts
│   ├── theme/                    # Dark emerald design system (#06452D, #087A46, #0DAA65, #E7F5ED)
│   └── providers/
│       └── core_providers.dart   # Riverpod singletons: LocalSessionNotifier, server, discovery, transfer, text
├── core/
│   ├── constants/                # app_constants.dart, network_constants.dart
│   ├── files/                    # file_source.dart, file_destination.dart, windows/android_saf adapters
│   ├── interop/                  # localsend_compat_poc.dart (isolated DTO PoC; not wired to production router)
│   ├── networking/               # LocalHttpServer, LocalHttpRouter, UDP multicast/broadcast, interface classifier
│   ├── platform/                 # Android/Windows MethodChannel & FFI bridges (WakeLock, SAF, Startup, Share)
│   ├── security/                 # LocalNetworkPolicy, PairingTokenGenerator
│   └── transfer/                 # TransferManager, TransferHttpClient, TransferQueue, SpeedTracker, SHA-256
├── features/
│   ├── browser_sharing/          # BrowserSessionManager, BrowserWebRouter, BrowserSecurityGuard, UI
│   ├── connections/              # ConnectionManager, ConnectionRecord
│   ├── devices/                  # PairedDevicesRepository, PairedDevice, DeviceDetailsScreen
│   ├── discovery/                # DiscoveryService, NearbyDevicesScreen, troubleshooting sheet
│   ├── history/                  # TransferHistoryRepository, HistoryScreen
│   ├── pairing/                  # PairingSessionManager, PairingHttpClient, QR screens
│   ├── sending/                  # SendSelectionProvider, SendScreen
│   ├── receiving/                # ReceiveScreen
│   ├── settings/                 # SettingsScreen
│   ├── text_sharing/             # TextShareManager, SafeTextShareInspector
│   └── transfers/                # IncomingTransferListener, IncomingTextListener, ActiveTransferScreen
├── l10n/                         # AppLocalizations (en, hi)
└── shared/                       # Shared models (DeviceIdentity, DiscoveredDevice) and Formatters
```

## Architectural Guarantees

1. **Zero Cloud Coupling:** No backend URLs, Firebase, Supabase, accounts, or analytics SDKs exist anywhere in `lib/`, `android/`, `windows/`, `assets/web/`, or `website/`.
2. **Unified Transfer Core:** Native peer-to-peer transfers and SimpleShare Web browser transfers share the same `TransferManager` queue, state model, conflict logic, and `.simpleshare.part` integrity pipeline.
3. **Unresolved / Planned Architectural Items:** Paired native-to-native TLS certificate pinning (`LocalSendProtocolConstants` PoC integration boundary) remains deferred until post-v1.0.0.
