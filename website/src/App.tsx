import React, { useCallback, useEffect, useState } from 'react';
import { Analytics } from '@vercel/analytics/react';
import { SpeedInsights } from '@vercel/speed-insights/react';
import { RoutePath, SiteLayout } from './layouts/SiteLayout';
import { About } from './pages/About';
import { Home } from './pages/Home';
import { PrivacyPolicy } from './pages/PrivacyPolicy';
import { Terms } from './pages/Terms';
import { faqs, siteConfig } from './data/siteConfig';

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

const ROUTE_BREADCRUMB: Record<RoutePath, string> = {
  '/': 'Home',
  '/about': 'About',
  '/privacy': 'Privacy Policy',
  '/terms': 'Terms & Conditions',
};

function buildJsonLd(path: RoutePath, origin: string) {
  const baseUrl = origin.replace(/\/+$/, '');
  const pageUrl = `${baseUrl}${path === '/' ? '/' : path}`;
  const meta = ROUTE_META[path];

  const publisherId = `${baseUrl}/#publisher`;
  const websiteId = `${baseUrl}/#website`;
  const softwareId = `${baseUrl}/#software`;

  const graph: Record<string, unknown>[] = [
    {
      '@type': 'Person',
      '@id': publisherId,
      name: siteConfig.publisherName,
      email: siteConfig.contactEmail,
      address: {
        '@type': 'PostalAddress',
        addressLocality: 'Kanpur',
        addressRegion: 'Uttar Pradesh',
        addressCountry: 'IN',
      },
      ...(siteConfig.githubUrl ? { sameAs: [siteConfig.githubUrl] } : {}),
    },
    {
      '@type': 'WebSite',
      '@id': websiteId,
      url: `${baseUrl}/`,
      name: siteConfig.productName,
      description: ROUTE_META['/'].description,
      publisher: { '@id': publisherId },
    },
    {
      '@type': 'SoftwareApplication',
      '@id': softwareId,
      name: siteConfig.productName,
      applicationCategory: 'UtilitiesApplication',
      operatingSystem: 'Android, Windows 10, Windows 11, Chrome, Microsoft Edge',
      softwareVersion: siteConfig.appVersion,
      license: 'https://www.apache.org/licenses/LICENSE-2.0',
      isAccessibleForFree: true,
      offers: {
        '@type': 'Offer',
        price: '0',
        priceCurrency: 'INR',
      },
      description: ROUTE_META['/'].description,
      screenshot: `${baseUrl}/screenshots/simpleshare-web-live.png`,
      author: { '@id': publisherId },
    },
    {
      '@type': 'BreadcrumbList',
      '@id': `${pageUrl}#breadcrumb`,
      itemListElement: [
        {
          '@type': 'ListItem',
          position: 1,
          name: 'Home',
          item: `${baseUrl}/`,
        },
        ...(path !== '/'
          ? [
              {
                '@type': 'ListItem',
                position: 2,
                name: ROUTE_BREADCRUMB[path],
                item: pageUrl,
              },
            ]
          : []),
      ],
    },
  ];

  if (path === '/') {
    graph.push(
      {
        '@type': 'WebPage',
        '@id': `${pageUrl}#webpage`,
        url: pageUrl,
        name: meta.title,
        description: meta.description,
        isPartOf: { '@id': websiteId },
        about: { '@id': softwareId },
        breadcrumb: { '@id': `${pageUrl}#breadcrumb` },
      },
      {
        '@type': 'FAQPage',
        '@id': `${pageUrl}#faq`,
        mainEntity: faqs.map((item) => ({
          '@type': 'Question',
          name: item.question,
          acceptedAnswer: {
            '@type': 'Answer',
            text: item.answer,
          },
        })),
      },
      {
        '@type': 'HowTo',
        '@id': `${pageUrl}#howto`,
        name: 'How to share files over local Wi-Fi with SimpleShare',
        description:
          'Transfer files directly between Android, Windows, and Chrome or Microsoft Edge without cloud uploads or user accounts.',
        step: [
          {
            '@type': 'HowToStep',
            position: 1,
            name: 'Join the same local network',
            text: 'Connect both devices to the same Wi-Fi network, mobile hotspot, or USB tethering connection.',
          },
          {
            '@type': 'HowToStep',
            position: 2,
            name: 'Discover peer or open SimpleShare Web',
            text: 'Wait for mDNS/UDP LAN discovery to list your peer, or open the local HTTP URL/QR code from Chrome or Microsoft Edge.',
          },
          {
            '@type': 'HowToStep',
            position: 3,
            name: 'Approve and stream directly',
            text: 'Select files or text on the sender and wait for explicit approval on the receiver before any file bytes are transferred.',
          },
        ],
      }
    );
  } else if (path === '/about') {
    graph.push({
      '@type': 'AboutPage',
      '@id': `${pageUrl}#webpage`,
      url: pageUrl,
      name: meta.title,
      description: meta.description,
      dateModified: '2026-12-15',
      isPartOf: { '@id': websiteId },
      mainEntity: { '@id': softwareId },
      author: { '@id': publisherId },
      breadcrumb: { '@id': `${pageUrl}#breadcrumb` },
    });
  } else {
    graph.push({
      '@type': 'WebPage',
      '@id': `${pageUrl}#webpage`,
      url: pageUrl,
      name: meta.title,
      description: meta.description,
      dateModified: '2026-12-15',
      isPartOf: { '@id': websiteId },
      publisher: { '@id': publisherId },
      breadcrumb: { '@id': `${pageUrl}#breadcrumb` },
    });
  }

  return {
    '@context': 'https://schema.org',
    '@graph': graph,
  };
}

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

    const origin = (siteConfig.siteUrl || window.location.origin).replace(
      /\/+$/,
      ''
    );
    const pageUrl = `${origin}${path === '/' ? '/' : path}`;

    const updateMeta = (selector: string, attr: string, content: string) => {
      const node = document.querySelector(selector);
      if (node) node.setAttribute(attr, content);
    };
    updateMeta('meta[name="description"]', 'content', meta.description);
    updateMeta('meta[property="og:title"]', 'content', meta.title);
    updateMeta('meta[property="og:description"]', 'content', meta.description);
    updateMeta('meta[property="og:url"]', 'content', pageUrl);
    updateMeta('meta[name="twitter:title"]', 'content', meta.title);
    updateMeta('meta[name="twitter:description"]', 'content', meta.description);

    const existingCanonical = document.querySelector('link[rel="canonical"]');
    if (existingCanonical) {
      existingCanonical.setAttribute('href', pageUrl);
    } else {
      const link = document.createElement('link');
      link.setAttribute('rel', 'canonical');
      link.setAttribute('href', pageUrl);
      document.head.appendChild(link);
    }

    let ldScript = document.getElementById(
      'simpleshare-jsonld'
    ) as HTMLScriptElement | null;
    if (!ldScript) {
      ldScript = document.createElement('script');
      ldScript.id = 'simpleshare-jsonld';
      ldScript.type = 'application/ld+json';
      document.head.appendChild(ldScript);
    }
    ldScript.textContent = JSON.stringify(buildJsonLd(path, origin));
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
