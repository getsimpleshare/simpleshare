## Summary
<!-- Concise description of what changed and why. -->

## Related Issue
<!-- Closes #123 -->

## Area
- [ ] Discovery / Networking
- [ ] Pairing & Trust Controls
- [ ] File / Text Transfer Engine
- [ ] SimpleShare Web (`assets/web/`)
- [ ] Android Native (`android/`)
- [ ] Windows Native (`windows/`)
- [ ] Promotional Website (`website/`)
- [ ] Documentation / CI

## Verification Checklist
- [ ] `dart format --output=none --set-exit-if-changed .` passed
- [ ] `flutter analyze` passed with zero issues
- [ ] `flutter test` passed cleanly
- [ ] `cd website && npm run build` passed (if `website/` modified)
- [ ] No cloud/account/analytics dependencies added
- [ ] Receiver approval, SHA-256 verification, and path traversal checks remain intact
- [ ] No secrets, keystores, `.env` files, or sensitive tokens included
