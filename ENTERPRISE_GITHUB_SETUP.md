# Enterprise GitHub Setup & Project Governance Guide

Repository Name: **`simpleshare`**  
Project Board Name: **`SimpleShare Engineering`**  
License: **Apache License 2.0** ([`LICENSE`](file:///e:/SimpleShare/LICENSE))

> **Environment Status Note:** Local checks (`git status`, `gh`, plugin accounts) confirmed this workspace is not yet initialized as a remote Git repo and neither GitHub CLI (`gh`) nor GitHub OAuth credentials are configured in this environment. No remote GitHub repository or Project has been created. Follow Sections 1–5 after authorizing your GitHub account.

---

## 1. Local Git Initialization & Publication Commands

Keep initial repository visibility **Private** until release assets, contact emails, and legal placeholders are finalized; change to **Public** only intentionally.

```powershell
cd e:\SimpleShare
git init -b main
git add .
git status   # Verify NO key.properties, *.jks, *.keystore, .env, or build/ files are staged
git commit -m "chore: initialize SimpleShare repository under Apache-2.0"
```

Create remote repository via GitHub UI or authenticated `gh` CLI (requires user sign-in):
```powershell
gh auth login
gh repo create simpleshare --private --source=. --remote=origin --push
```

Or add an existing remote manually:
```powershell
git remote add origin https://github.com/<OWNER>/simpleshare.git
git push -u origin main
```

---

## 2. Git Branching & Protection Recommendations (`main`)

Recommended branches:
- `main` — stable, releasable production branch (protected; no direct pushes).
- `develop` — optional integration branch if multiple features land concurrently.
- `feature/*`, `fix/*`, `release/*`, `hotfix/*` — short-lived PR branches.

Configure in GitHub UI (**Settings → Branches → Branch protection rules / Rulesets** for `main`):
1. Require a pull request before merging (at least `1` approval + dismiss stale approvals on new commits).
2. Require status checks to pass before merging:
   - `Format, Analyze & Unit/E2E Tests` (`.github/workflows/flutter-ci.yml`)
   - `Typecheck & Vite Build` (`.github/workflows/website-ci.yml` when `website/` changes)
   - `Dependency Review (PRs)` / `CodeQL Analysis` (`.github/workflows/security.yml`)
3. Require conversation resolution before merging; disallow force-pushes and branch deletion.
4. Populate [`.github/CODEOWNERS`](file:///e:/SimpleShare/.github/CODEOWNERS) with real `@<OWNER>` / team handles before enabling Code Owner reviews.

---

## 3. Repository Security Controls (Manual GitHub Activation)

Files already prepared locally:
- [`.github/dependabot.yml`](file:///e:/SimpleShare/.github/dependabot.yml) (weekly updates for `pub`, `npm /website`, `gradle /android`, and `github-actions`)
- [`.github/workflows/security.yml`](file:///e:/SimpleShare/.github/workflows/security.yml) (CodeQL JS/TS + PR dependency review)
- [`SECURITY.md`](file:///e:/SimpleShare/SECURITY.md) & [`.gitignore`](file:///e:/SimpleShare/.gitignore)

After pushing to GitHub, manually verify and enable under **Repository Settings → Code security and analysis**:
- Dependency graph
- Dependabot alerts & security updates
- Private vulnerability reporting
- Secret scanning & Push protection (available for public repos or GitHub Advanced Security orgs)

---

## 4. Issue Labels & Milestones

### Labels to Create (`Issues → Labels` or via `gh label create`)

| Label | Suggested Color | Scope |
|---|---|---|
| `feature` | `#087A46` | New user-facing capabilities |
| `enhancement` | `#0DAA65` | Improvements to existing features |
| `bug` | `#D94B4B` | Reproducible defects |
| `security` | `#B60205` | Auth, tokens, paths, transport TLS |
| `performance` | `#FBCA04` | Throughput, I/O, hashing, memory |
| `documentation` | `#0E8A16` | Docs, guides, legal drafts |
| `testing` | `#BFD4F2` | Automated tests & hardware QA |
| `android` | `#3DDC84` | Android Kotlin/SAF/Play release |
| `windows` | `#0078D4` | Windows runner/CNG/MSIX |
| `browser` | `#5319E7` | SimpleShare Web (`assets/web/`) & `website/` |
| `networking` | `#1D76DB` | UDP discovery, HTTP registration, firewall |
| `transfer-engine` | `#006B75` | Streaming, resume, SHA-256, compression |
| `good-first-issue` | `#7057FF` | Scoped onboarding tasks |
| `priority-high` | `#D93F0B` | Release blocker / P1 |
| `priority-medium` | `#FBCA04` | Scheduled P2 |
| `priority-low` | `#C5DEF5` | Nice-to-have P3 |

### Milestones (`Issues → Milestones`, No Arbitrary Due Dates)

1. `v0.1.0 — Core Networking`
2. `v0.2.0 — Pairing and File Transfers`
3. `v0.3.0 — Browser Sharing`
4. `v0.4.0 — Performance and Security`
5. `v0.5.0 — Feature Completeness`
6. `v1.0.0 — Production Launch`

---

## 5. GitHub Project Setup: `SimpleShare Engineering`

Create in GitHub UI (**Projects → New project**) linked to `<OWNER>/simpleshare`:

1. **Custom Fields:**
   - `Status` (Single select): `Backlog`, `Ready`, `In Progress`, `In Review`, `Done`
   - `Priority` (Single select): `High`, `Medium`, `Low`
   - `Issue Type` (Single select): `Feature`, `Bug`, `Security`, `Performance`, `Docs`, `Release`
   - `Platform` (Single select): `Android`, `Windows`, `SimpleShare Web`, `Promotional Website`, `Cross-Platform`
   - `Target Version` (Text or Iteration/Single select): e.g. `v1.0.0`
   - `Start Date` (Date)
   - `Due Date` (Date — optional per sprint/task)
2. **Five Project Views:**
   - **Product Roadmap** (Roadmap layout grouped by `Target Version` / Milestone)
   - **Development Board** (Board layout grouped by `Status`: `Backlog → Ready → In Progress → In Review → Done`)
   - **Bugs & Issues** (Table filtered `label:bug` sorted by `Priority`)
   - **Security Tracking** (Table filtered `label:security` tracking TLS pinning & Play/MSIX compliance)
   - **Release Planning** (Table grouped by Milestone `v1.0.0 — Production Launch` / `Platform`)
3. **Update Placeholders Once Repo URL Exists:** Replace `OWNER` in [`.github/ISSUE_TEMPLATE/config.yml`](file:///e:/SimpleShare/.github/ISSUE_TEMPLATE/config.yml), configure real `@OWNER` in [`.github/CODEOWNERS`](file:///e:/SimpleShare/.github/CODEOWNERS), and set `[Security contact]` in [`SECURITY.md`](file:///e:/SimpleShare/SECURITY.md) & [`CODE_OF_CONDUCT.md`](file:///e:/SimpleShare/CODE_OF_CONDUCT.md).
