# SimpleShare — Network Compatibility & Topology Guide

## 1. Local Discovery & Transport Matrix

| Network Scenario | Discovery Path | Expected Behavior & SimpleShare Mitigation | Verified In |
|---|---|---|---|
| **Home / Office Wi-Fi (Same SSID)** | UDP Multicast `239.255.42.99:45454` → Broadcast → HTTP `register` | Instant bidirectional discovery; if router IGMP snooping drops multicast, **Phase 6** HTTP `probeKnownEndpoints` probes gateway `.1` and saved peer IPs (`POST /api/v1/register`). | Live UDP multicast test + HTTP `/register` loopback test |
| **Android / Windows Mobile Hotspot** | UDP Broadcast (`NetworkInterfaceService` prefix) + HTTP `register` | Gateway IP (typically `192.168.43.1`, `192.168.137.1`, `172.20.10.1`) often hosts the hotspot owner. `probeKnownEndpoints` targets `.1` gateway + paired peers directly without multicast reliance. | Static subnet classification + loopback HTTP `register` test |
| **USB Tethering (RNDIS / NCM)** | Interface detection (`DeviceInterfaceKind`) + HTTP `register` / Manual IP | Detected on local subnet (`192.168.42.x` / `192.168.x.x`); users can connect directly via Manual IP/QR or HTTP `.1` gateway probe. | Interface classifier unit tests |
| **Guest / Enterprise Wi-Fi (AP Isolation)** | Router blocks peer-to-peer Wi-Fi client traffic | Neither UDP nor peer-to-peer HTTP can traverse isolated stations. [`showDiscoveryTroubleshootingDialog`](file:///e:/SimpleShare/lib/features/discovery/presentation/discovery_troubleshooting_sheet.dart) explicitly explains AP Isolation and recommends mobile hotspot or Private Wi-Fi. | UI troubleshooting sheet |
| **VPNs & Virtual Adapters (WSL / Hyper-V / Tailscale)** | Deprioritized / filtered by `NetworkInterfaceService` | `NetworkInterfaceService` prioritizes physical Wi-Fi / Ethernet / Hotspot subnets; troubleshooting guide advises pausing split/full-tunnel VPNs during local pairing. | `network_interface_service_test.dart` |

---

## 2. Firewall & Permission Requirements

- **Windows Defender Firewall:** Windows binaries must be allowed on **Private** networks for inbound TCP on SimpleShare's dynamic/preferred HTTP port (`45821` default, falling back to ephemeral) and UDP `45454`. SimpleShare binds cleanly to LAN interfaces and warns users against Public Wi-Fi profiles in [`discovery_troubleshooting_sheet.dart`](file:///e:/SimpleShare/lib/features/discovery/presentation/discovery_troubleshooting_sheet.dart).
- **Android Manifest Permissions:** Uses `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE`, `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_DATA_SYNC`, `POST_NOTIFICATIONS`, and `CAMERA` (QR scanning only). No legacy external storage permissions (`READ/WRITE/MANAGE_EXTERNAL_STORAGE`).
- **SimpleShare Web (`http://<lan-ip>:<port>/?token=...`):** Works offline in Chrome/Edge over LAN HTTP without certificates; uses direct File System Access (`showDirectoryPicker`) when Secure Context is present and safe `Blob` download fallback otherwise.

---

## 3. Physical Hardware Testing Status

All network-layer tests (`udp_multicast_live_test.dart`, `browser_dom_smoke_test.dart` on real Chrome `158` & Edge `158`, `connection_handshake_e2e_test.dart`, `transfer_manager_e2e_test.dart`, `phase6_features_test.dart`) were executed and verified on the Windows 11 development host. Multi-device physical RF runs (Android ↔ Android, Android ↔ Windows over 2.4/5 GHz Wi-Fi, hotspot, and USB tethering) remain pending physical Android device attachment and SDK license acceptance.
