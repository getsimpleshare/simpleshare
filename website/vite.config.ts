import fs from 'node:fs';
import path from 'node:path';
import { defineConfig, Plugin } from 'vite';
import react from '@vitejs/plugin-react';

function resolveSiteUrl(): string {
  const explicit = (process.env.VITE_SITE_URL ?? '').trim().replace(/\/+$/, '');
  if (explicit) return explicit;
  const vercelProd = (process.env.VERCEL_PROJECT_PRODUCTION_URL ?? '').trim();
  if (vercelProd) return `https://${vercelProd}`;
  const vercelUrl = (process.env.VERCEL_URL ?? '').trim();
  if (vercelUrl) return `https://${vercelUrl}`;
  return '';
}

function seoStaticFilesPlugin(): Plugin {
  return {
    name: 'simpleshare-seo-static-files',
    writeBundle(options) {
      const outDir = options.dir ? path.resolve(options.dir) : path.resolve('dist');
      const siteUrl = resolveSiteUrl();

      const targets = ['sitemap.xml', 'robots.txt', 'llms.txt'];
      for (const file of targets) {
        const fullPath = path.join(outDir, file);
        if (!fs.existsSync(fullPath)) continue;
        let content = fs.readFileSync(fullPath, 'utf8');
        content = content.replaceAll('{{SITE_URL}}', siteUrl);
        if (file === 'robots.txt') {
          content = content.replace(
            '{{SITEMAP_LINE}}',
            siteUrl
              ? `Sitemap: ${siteUrl}/sitemap.xml`
              : '# Set VITE_SITE_URL (auto-set on Vercel) to emit absolute Sitemap URL.'
          );
        }
        // Normalize sitemap namespace cleanly
        if (file === 'sitemap.xml') {
          content = content.replace(
            'http://www.sitemaps.org/schemas/sitemap.9',
            'http://www.sitemaps.org/schemas/sitemap/0.9'
          );
        }
        fs.writeFileSync(fullPath, content, 'utf8');
      }
    },
  };
}

export default defineConfig({
  plugins: [react(), seoStaticFilesPlugin()],
  build: {
    outDir: 'dist',
    sourcemap: false,
  },
});
