# Security Policy

## Supported Scope

| Component | Target Platforms / Status |
|---|---|
| `simpleshare` Flutter app | Android, Windows (`v1.0.0+1` pre-publication) |
| `SimpleShare Web` (`assets/web/`) | Modern Chrome & Edge on local LAN |
| Promotional Website (`website/`) | Static web deployment (`v1.0.0`) |

---

## Reporting a Vulnerability

**Please do not report security vulnerabilities through public GitHub issues.**

Until private GitHub Security Advisories and a maintainer contact address are configured on the live repository:
- Enable **GitHub Private Vulnerability Reporting** under *Repository Settings → Code security and analysis* before making the repository public.
- Direct private reports to: `[Security contact email — configure before public release]`.

When reporting, include:
1. Affected component (`discovery`, `pairing`, `transfer-engine`, `browser-sharing`, `android-saf`, `windows`, or `website`).
2. Reproduction steps or proof-of-concept payload.
3. Network topology (Wi-Fi, hotspot, USB tethering, loopback) and potential impact.

---

## Security Architecture & Known Disclosures

- **No Cloud Attack Surface:** SimpleShare stores paired identities, history, and files strictly on user devices.
- **Auth & Token Scoping:** QR pairing tokens (`3 min` TTL) and browser bootstrap tokens are single-use; transfer `uploadToken` values (`2 h` TTL) are generated via `Random.secure()` only after explicit receiver consent and verified using constant-time equality.
- **Browser Isolation:** SimpleShare Web checks `Host`, `Origin`, `X-SimpleShare-CSRF`, and per-client ownership (`maxBrowserClients = 5`).
- **Filesystem Safety:** Incoming relative paths block `..`, drive letters, control bytes, Windows DOS reserved names, `.simpleshare.part` spoofing, and symlinks; SHA-256 checksums are verified before file promotion.
- **Known Residual Limitation:** Local P2P transfers and SimpleShare Web currently use cleartext HTTP over private LAN subnets so browsers can connect without custom TLS certificates. Do **not** use SimpleShare to transmit confidential payloads on untrusted public Wi-Fi networks until pinned native-to-native TLS is implemented.

---

## Repository Hygiene Rules

Never commit:
- `android/key.properties`, `*.jks`, `*.keystore`, `*.pfx`, `*.p12`
- `.env`, API tokens, PATs, or store credentials
- Real user transfer logs or private network captures
