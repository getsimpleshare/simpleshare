import React, { useState } from 'react';
import { CloseIcon, MenuIcon } from '../components/Icons';
import { siteConfig } from '../data/siteConfig';

export type RoutePath = '/' | '/about' | '/privacy' | '/terms';

interface SiteLayoutProps {
  currentPath: RoutePath;
  onNavigate: (path: RoutePath, hash?: string) => void;
  children: React.ReactNode;
}

export const SiteLayout: React.FC<SiteLayoutProps> = ({
  currentPath,
  onNavigate,
  children,
}) => {
  const [menuOpen, setMenuOpen] = useState(false);

  const handleLink = (
    e: React.MouseEvent<HTMLAnchorElement>,
    path: RoutePath,
    hash?: string
  ) => {
    e.preventDefault();
    setMenuOpen(false);
    onNavigate(path, hash);
  };

  return (
    <>
      <a className="skip-link" href="#main-content">
        Skip to content
      </a>

      <header className="site-header">
        <div className="container header-inner">
          <a
            href="/"
            className="brand-link"
            onClick={(e) => handleLink(e, '/')}
          >
            <img
              src="/logo/simpleshare-logo.png"
              alt="SimpleShare logo"
              className="brand-logo"
              width={38}
              height={38}
            />
            <span>
              <span className="brand-name">{siteConfig.productName}</span>
              <span className="brand-tag">{siteConfig.tagline}</span>
            </span>
          </a>

          <nav className="desktop-nav" aria-label="Main navigation">
            <a
              href="/"
              className={`nav-link${currentPath === '/' ? ' active' : ''}`}
              onClick={(e) => handleLink(e, '/')}
            >
              Home
            </a>
            <a
              href="/about"
              className={`nav-link${currentPath === '/about' ? ' active' : ''}`}
              onClick={(e) => handleLink(e, '/about')}
            >
              About
            </a>
            <a
              href="/privacy"
              className={`nav-link${currentPath === '/privacy' ? ' active' : ''}`}
              onClick={(e) => handleLink(e, '/privacy')}
            >
              Privacy Policy
            </a>
            <a
              href="/terms"
              className={`nav-link${currentPath === '/terms' ? ' active' : ''}`}
              onClick={(e) => handleLink(e, '/terms')}
            >
              Terms &amp; Conditions
            </a>
          </nav>

          <div className="header-actions">
            <a
              href="/#downloads"
              className="btn btn-primary btn-sm header-cta"
              onClick={(e) => handleLink(e, '/', 'downloads')}
            >
              Downloads
            </a>
            <button
              type="button"
              className="menu-toggle"
              aria-expanded={menuOpen}
              aria-label={menuOpen ? 'Close navigation menu' : 'Open navigation menu'}
              onClick={() => setMenuOpen((prev) => !prev)}
            >
              {menuOpen ? <CloseIcon /> : <MenuIcon />}
            </button>
          </div>
        </div>

        <nav
          className={`mobile-drawer${menuOpen ? ' open' : ''}`}
          aria-label="Mobile navigation"
        >
          <a
            href="/"
            className={`nav-link${currentPath === '/' ? ' active' : ''}`}
            onClick={(e) => handleLink(e, '/')}
          >
            Home
          </a>
          <a
            href="/about"
            className={`nav-link${currentPath === '/about' ? ' active' : ''}`}
            onClick={(e) => handleLink(e, '/about')}
          >
            About
          </a>
          <a
            href="/privacy"
            className={`nav-link${currentPath === '/privacy' ? ' active' : ''}`}
            onClick={(e) => handleLink(e, '/privacy')}
          >
            Privacy Policy
          </a>
          <a
            href="/terms"
            className={`nav-link${currentPath === '/terms' ? ' active' : ''}`}
            onClick={(e) => handleLink(e, '/terms')}
          >
            Terms &amp; Conditions
          </a>
          <a
            href="/#downloads"
            className="btn btn-primary"
            style={{ marginTop: 8 }}
            onClick={(e) => handleLink(e, '/', 'downloads')}
          >
            View Downloads
          </a>
        </nav>
      </header>

      <main id="main-content">{children}</main>

      <footer className="site-footer">
        <div className="container">
          <div className="footer-grid">
            <div>
              <a
                href="/"
                className="brand-link"
                onClick={(e) => handleLink(e, '/')}
              >
                <img
                  src="/logo/simpleshare-logo.png"
                  alt="SimpleShare logo"
                  className="brand-logo"
                  width={38}
                  height={38}
                />
                <span className="brand-name">{siteConfig.productName}</span>
              </a>
              <p className="req-text" style={{ marginTop: 12, maxWidth: 360 }}>
                Offline peer-to-peer local network file sharing for Android,
                Windows, and local web browsers. Share freely. Connect directly.
              </p>
            </div>

            <div className="footer-col">
              <h3>Pages</h3>
              <ul className="footer-links">
                <li>
                  <a href="/" onClick={(e) => handleLink(e, '/')}>
                    Home
                  </a>
                </li>
                <li>
                  <a href="/about" onClick={(e) => handleLink(e, '/about')}>
                    About
                  </a>
                </li>
                <li>
                  <a href="/#downloads" onClick={(e) => handleLink(e, '/', 'downloads')}>
                    Downloads
                  </a>
                </li>
                <li>
                  <a href="/#faq" onClick={(e) => handleLink(e, '/', 'faq')}>
                    FAQ
                  </a>
                </li>
                <li>
                  <a href="/#donate" onClick={(e) => handleLink(e, '/', 'donate')}>
                    Donate
                  </a>
                </li>
              </ul>
            </div>

            <div className="footer-col">
              <h3>Legal &amp; Project</h3>
              <ul className="footer-links">
                <li>
                  <a href="/privacy" onClick={(e) => handleLink(e, '/privacy')}>
                    Privacy Policy
                  </a>
                </li>
                <li>
                  <a href="/terms" onClick={(e) => handleLink(e, '/terms')}>
                    Terms &amp; Conditions
                  </a>
                </li>
                {siteConfig.githubUrl ? (
                  <li>
                    <a
                      href={siteConfig.githubUrl}
                      target="_blank"
                      rel="noopener noreferrer"
                    >
                      GitHub Repository
                    </a>
                  </li>
                ) : (
                  <li>GitHub Repository: Pending public release</li>
                )}
                <li>
                  <a href={`mailto:${siteConfig.contactEmail}`}>
                    {siteConfig.contactEmail}
                  </a>
                </li>
              </ul>
            </div>
          </div>

          <div className="footer-bottom">
            <span>
              &copy; {new Date().getFullYear()} SimpleShare &bull; Publisher:{' '}
              {siteConfig.publisherName} ({siteConfig.postalAddress})
            </span>
            <span>SimpleShare Web runs locally on your host device, not online.</span>
          </div>
        </div>
      </footer>
    </>
  );
};
