# Network Discovery & Local Topology Design

SimpleShare operates exclusively on local area networks (Wi-Fi, mobile hotspots, Ethernet, and USB tethering).

## 1. Interface Selection (`NetworkInterfaceService`)

Before binding or announcing, `NetworkInterfaceService` inspects `NetworkInterface.list()` and filters out loopback (`127.0.0.0/8`), link-local (`169.254.0.0/16`), and lower-priority virtual interfaces where possible, ranking physical Wi-Fi, hotspot/tethering (`DeviceInterfaceKind`), and Ethernet IPv4 interfaces first.

## 2. Three-Tier Discovery Strategy

1. **UDP Multicast (`UdpMulticastTransport`):** Joins `239.255.42.99` on UDP port `45454` (`TTL 1`). On Android, `AndroidMulticastLock` acquires `WifiManager.MulticastLock` via `MainActivity.kt` while active.
2. **UDP Broadcast Fallback (`UdpBroadcastTransport`):** Sends subnet broadcast and limited broadcast (`255.255.255.255`) packets (`DiscoveryPacket`) when multicast is filtered by consumer routers.
3. **Two-Way HTTP Registration (`POST /api/v1/register`):**
   - `DiscoveryService.probeKnownEndpoints` probes saved paired peer IPs and the active `.1` subnet gateway (essential on Android/Windows hotspots where multicast packets are dropped).
   - Remote hosts receiving `/api/v1/register` validate payloads with `DiscoveryPacket.tryParseMap`, upsert the caller (`DiscoverySource.httpRegister`), and return their own identity so both sides see each other simultaneously.

## 3. Session Lifecycle & Interface Changes

`LocalSessionNotifier` (`core_providers.dart`) binds `LocalHttpServer` on preferred TCP port `45821` (with clean ephemeral fallback if busy), watches interface changes on a `10 s` timer, and updates `discoveryService` without emitting redundant UI stream events for unchanged heartbeats.

## 4. Network Diagnostics UI

[`discovery_troubleshooting_sheet.dart`](file:///e:/SimpleShare/lib/features/discovery/presentation/discovery_troubleshooting_sheet.dart) surfaces active local IPv4 subnets, router AP-Isolation checks, VPN warnings, and Windows Defender Private-profile firewall guidance.
