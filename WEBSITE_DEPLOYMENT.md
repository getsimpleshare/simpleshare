# SimpleShare — Promotional Website Deployment Guide

**Website Directory:** [`website/`](file:///e:/SimpleShare/website)  
**Production Output:** `website/dist/`  
**Separation Boundary:** Host `website/dist/` strictly as an online public static site; **do not** merge it with the native app’s offline LAN server (`BrowserWebRouter` / `assets/web/`).

---

## 1. Local Production Build

```powershell
cd e:\SimpleShare\website
npm install
npm run build
```

Verified build output (`vite v5.4.21`):
- `dist/index.html` (`1.14 kB`)
- `dist/assets/index-*.css` (`10.41 kB` / `2.63 kB` gzip)
- `dist/assets/index-*.js` (`204.86 kB` / `62.52 kB` gzip)
- Static assets copied cleanly: `logo/simpleshare-logo.png`, `logo/favicon.png`, `screenshots/simpleshare-web-live.png`, `robots.txt`, `sitemap.xml`, `_headers`.

---

## 2. Environment Variables (`website/.env.example`)

Copy `website/.env.example` to `.env` before building if release links or domain settings are ready. Never commit `.env` secrets (`website/.gitignore` and root `.gitignore` ignore `.env*`).

| Variable | Purpose | Behavior When Unset |
|---|---|---|
| `VITE_SITE_URL` | Canonical HTTPS base URL (e.g. `https://example.com`) | `<link rel="canonical">` omitted safely |
| `VITE_ANDROID_PLAY_URL` | Verified Google Play URL | Download button shows coming-soon disabled state |
| `VITE_ANDROID_APK_URL` | Verified signed APK/AAB URL | Download action omitted |
| `VITE_WINDOWS_STORE_URL` | Verified Microsoft Store URL | Download button shows coming-soon disabled state |
| `VITE_WINDOWS_MSIX_URL` | Verified signed MSIX URL | Download action omitted |
| `VITE_GITHUB_URL` | Public source repository URL | Footer shows `"Pending configuration"` |
| `VITE_CONTACT_EMAIL` | Published support/privacy email | Pages display `[Contact email]` placeholder |

---

## 3. Hosting & SPA Routing Configuration

Because the site uses client-side History routing (`/`, `/about`, `/privacy`, `/terms`), configure SPA fallback rewrites to `/index.html` (`200`) on your static host:
- **Cloudflare Pages / Netlify:** Deploy `website/dist`; `website/public/_headers` automatically applies `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, `Permissions-Policy`, and strict `Content-Security-Policy`. For SPA fallback, add host redirect rule `/* /index.html 200` on Netlify (`_redirects` if targeting Netlify).
- **Nginx:** Serve `dist/` with `try_files $uri $uri/ /index.html;` inside a `443 ssl http2` block with TLS 1.2/1.3 certificates and matching security headers.
- **HTTPS Requirement:** Enforce HTTPS + HSTS at the edge/DNS provider before configuring canonical URLs or app-store Privacy Policy URLs.
- **Pre-Deploy SEO Update:** Replace relative paths in `website/public/sitemap.xml` and uncomment `Sitemap:` in `website/public/robots.txt` once `VITE_SITE_URL` domain is finalized.

---

## 4. Deployment Verification Checklist

- [ ] Legal placeholders replaced in `PrivacyPolicy.tsx` & `Terms.tsx` and reviewed by legal counsel
- [ ] HTTPS certificate active and HTTP → HTTPS redirect verified
- [ ] `/`, `/about`, `/privacy`, `/terms` return HTTP `200` on hard reload (SPA fallback active)
- [ ] Security headers present (`X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `CSP`)
- [ ] Zero console errors or broken asset URLs across desktop, tablet, and mobile viewports
