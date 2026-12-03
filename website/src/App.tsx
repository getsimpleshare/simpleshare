import React, { useCallback, useEffect, useState } from 'react';
import { Analytics } from '@vercel/analytics/react';
import { SpeedInsights } from '@vercel/speed-insights/react';
import { RoutePath, SiteLayout } from './layouts/SiteLayout';
import { About } from './pages/About';
import { Home } from './pages/Home';
import { PrivacyPolicy } from './pages/PrivacyPolicy';
import { Terms } from './pages/Terms';
import { siteConfig } from './data/siteConfig';

const ROUTE_META: Record<
  RoutePath,
  { title: string; description: string }
> = {
  '/': {
    title: 'SimpleShare — Share freely. Connect directly.',
    description:
      'Move files directly between Android, Windows, and local browsers over your Wi-Fi, hotspot, or USB tethering network. No cloud uploads. No accounts.',
  },
  '/about': {
    title: 'About SimpleShare — Fast. Private. Offline.',
    description:
      'Learn how SimpleShare keeps local file sharing fast, private, and free of cloud accounts across Android, Windows, and Chrome/Edge.',
  },
  '/privacy': {
    title: 'Privacy Policy — SimpleShare',
    description:
      'Read SimpleShare’s technical privacy disclosures covering local device discovery, peer transfers, SimpleShare Web, permissions, and DPDPA 2023 readiness.',
  },
  '/terms': {
    title: 'Terms & Conditions — SimpleShare',
    description:
      'Terms and Conditions governing the SimpleShare local file-sharing application, SimpleShare Web, and promotional website.',
  },
};

function normalizePath(pathname: string): RoutePath {
  const cleaned = pathname.replace(/\/+$/, '') || '/';
  if (cleaned === '/about' || cleaned === '/privacy' || cleaned === '/terms') {
    return cleaned;
  }
  return '/';
}

export const App: React.FC = () => {
  const [path, setPath] = useState<RoutePath>(() =>
    normalizePath(window.location.pathname)
  );

  const navigate = useCallback((nextPath: RoutePath, hash?: string) => {
    const targetUrl = hash ? `${nextPath}#${hash}` : nextPath;
    if (window.location.pathname + window.location.hash !== targetUrl) {
      window.history.pushState({}, '', targetUrl);
    }
    setPath(nextPath);

    if (hash) {
      requestAnimationFrame(() => {
        const el = document.getElementById(hash);
        if (el) el.scrollIntoView({ behavior: 'smooth' });
      });
    } else {
      window.scrollTo({ top: 0, behavior: 'smooth' });
    }
  }, []);

  useEffect(() => {
    const onPopState = () => {
      setPath(normalizePath(window.location.pathname));
    };
    window.addEventListener('popstate', onPopState);
    return () => window.removeEventListener('popstate', onPopState);
  }, []);

  useEffect(() => {
    const meta = ROUTE_META[path];
    document.title = meta.title;

    const updateMeta = (selector: string, attr: string, content: string) => {
      const node = document.querySelector(selector);
      if (node) node.setAttribute(attr, content);
    };
    updateMeta('meta[name="description"]', 'content', meta.description);
    updateMeta('meta[property="og:title"]', 'content', meta.title);
    updateMeta('meta[property="og:description"]', 'content', meta.description);

    const existingCanonical = document.querySelector('link[rel="canonical"]');
    if (siteConfig.siteUrl) {
      const canonicalHref = `${siteConfig.siteUrl.replace(/\/+$/, '')}${path === '/' ? '/' : path}`;
      if (existingCanonical) {
        existingCanonical.setAttribute('href', canonicalHref);
      } else {
        const link = document.createElement('link');
        link.setAttribute('rel', 'canonical');
        link.setAttribute('href', canonicalHref);
        document.head.appendChild(link);
      }
    } else if (existingCanonical) {
      existingCanonical.remove();
    }
  }, [path]);

  return (
    <>
      <SiteLayout currentPath={path} onNavigate={navigate}>
        {path === '/' && <Home />}
        {path === '/about' && <About />}
        {path === '/privacy' && <PrivacyPolicy />}
        {path === '/terms' && <Terms />}
      </SiteLayout>
      <Analytics />
      <SpeedInsights />
    </>
  );
};
