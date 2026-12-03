# Contributing to SimpleShare

Thank you for helping improve **SimpleShare** (*Share freely. Connect directly.*).

## Engineering Principles

Every contribution must respect SimpleShare's core product guarantees:
1. **Offline-First & Local-Only:** Never add cloud backends, mandatory user accounts, external signaling servers, telemetry, or analytics.
2. **Speed & Bounded Memory:** Stream file payloads cleanly (`O(chunk)` memory); avoid full-file buffering and run `benchmark/transfer_benchmark_test.dart` when modifying `lib/core/transfer/`.
3. **Consent & Security First:** Keep incoming transfer confirmation required by default, preserve SHA-256 verification before file promotion, keep path/symlink validation strict, and never log secrets or tokens.
4. **No Fake Claims:** Document verified platform support and real test observations honestly.

---

## Git Branching & Workflow

- `main`: Protected production-ready branch. All changes arrive via Pull Requests.
- `develop`: Optional integration branch if team velocity warrants staging multi-feature integrations.
- `feature/<short-slug>`: New capabilities or enhancements.
- `fix/<short-slug>`: Bug fixes.
- `release/vX.Y.Z`: Release stabilization, changelogs, and version bumps.
- `hotfix/<short-slug>`: Urgent production patches branched from `main`.

### Commit Message Style
Use clear imperative commit messages summarizing scope and intent, e.g.:
- `feat(transfer): support per-offer conflict policy selector`
- `fix(web): hide workspace panel on host session disconnect`
- `docs(security): document cleartext LAN HTTP scope`

---

## Local Verification Checklist (Required Before Opening a PR)

For Flutter/Dart/Native changes:
```bash
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

For `website/` changes:
```bash
cd website
npm ci
npm run build
```

Do not commit generated keys (`android/key.properties`, `*.jks`, `*.keystore`, `.env`), temporary test dumps, or unapproved store screenshots.

---

## Versioning Policy

SimpleShare follows **Semantic Versioning (`MAJOR.MINOR.PATCH`)**:
- **MAJOR (`X.0.0`)**: Breaking local discovery/transfer protocol changes or incompatible storage/API shifts.
- **MINOR (`0.Y.0`)**: Backward-compatible features and UX additions.
- **PATCH (`0.0.Z`)**: Backward-compatible bug fixes, security patches, and performance refinements.

---

## Licensing

By submitting a contribution to SimpleShare, you agree that your contributions are licensed under the **Apache License, Version 2.0** ([`LICENSE`](file:///e:/SimpleShare/LICENSE)).
