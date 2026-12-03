# Windows Native Integration & Packaging Guide

**Executable Name:** `simpleshare.exe` ([`windows/runner/Runner.rc`](file:///e:/SimpleShare/windows/runner/Runner.rc))

## 1. Native Windows Capabilities (`dart:ffi` & Runner)

- **CNG Hardware SHA-256 (`windows_bcrypt_sha256.dart`):** Calls `bcrypt.dll` (`BCryptOpenAlgorithmProvider`, `BCryptCreateHash`, `BCryptHashData`, `BCryptFinishHash`) with automatic pure-Dart fallback.
- **Screen Wake Lock (`screen_wakelock_manager.dart`):** Calls `kernel32.dll` `SetThreadExecutionState(ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED)` during active transfers.
- **Desktop Ergonomics:** `NavigationRail` layout, `desktop_drop` File Explorer drag-and-drop, `CallbackShortcuts` (`Ctrl+1..5`, `F5`), `onExitRequested` confirmation dialog, and optional per-user HKCU Run entry (`WindowsStartupHelper`).

## 2. MSIX Capability & Firewall Scope

See [`windows/MSIX_PACKAGING.md`](file:///e:/SimpleShare/windows/MSIX_PACKAGING.md) and [`windows/AppxManifest.template.xml`](file:///e:/SimpleShare/windows/AppxManifest.template.xml):
- Declare strictly `runFullTrust` + `privateNetworkClientServer` (never `internetClient`).
- Windows Defender Firewall should allow inbound connections on Private network profiles.

## 3. Build Prerequisite

`flutter build windows --release` requires **Visual Studio 2022** with the **Desktop development with C++** workload and Windows SDK. Build execution on the current host reported `Unable to find suitable Visual Studio toolchain` and requires VS C++ completion before producing `.exe` / MSIX packages.
