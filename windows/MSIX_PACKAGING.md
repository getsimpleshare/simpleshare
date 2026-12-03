# Windows Packaging & Local Network Capabilities (MSIX)

SimpleShare communicates strictly over local area networks (Wi-Fi, Ethernet, mobile hotspots, and USB tethering) using UDP multicast discovery (`239.255.42.99:45454`) and a local HTTP server (`dart:io` `HttpServer`).

## Required MSIX Capabilities

When packaging SimpleShare as a Windows MSIX app (for example, via `msix` or an `AppxManifest.xml`), declare **only** the private-network capability:

```xml
<Capabilities>
  <Capability Name="privateNetworkClientServer" />
</Capabilities>
```

### Why `privateNetworkClientServer`?
- Allows outbound and inbound TCP/UDP connections on **private / home / work** local networks (required for receiving UDP multicast discovery packets and accepting incoming local HTTP connections from peer devices).
- **Do not** add `<Capability Name="internetClient" />` or `<Capability Name="internetClientServer" />`: SimpleShare operates offline without internet access, cloud APIs, or remote servers.

## Windows Firewall & Network Profile Notes
- On first launch as an unpackaged Win32 binary, Windows Defender Firewall may prompt to allow `simpleshare.exe` on Private networks.
- If discovery or HTTP connections fail between devices on Windows, ensure the active Wi-Fi or hotspot connection is set to a **Private** network profile (not Public) or allow `simpleshare.exe` on Private networks.
- Loopback/multicast behavior on single-host tests works locally, while cross-device discovery requires both devices to be on the same subnet with multicast or future broadcast/manual-IP fallback enabled.
