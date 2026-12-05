import React, { useState } from 'react';
import { DonateCard } from '../components/DonateCard';
import { HeroGraphic } from '../components/HeroGraphic';
import {
  AndroidIcon,
  BrowserIcon,
  ChevronIcon,
  DevicesIcon,
  FolderIcon,
  OfflineIcon,
  PrivacyIcon,
  SparkIcon,
  SpeedIcon,
  WindowsIcon,
} from '../components/Icons';
import {
  faqs,
  PlatformReleaseInfo,
  platformReleases,
  showcaseScreens,
  siteConfig,
} from '../data/siteConfig';

const renderPlatformIcon = (id: PlatformReleaseInfo['id']) => {
  if (id === 'android') return <AndroidIcon />;
  if (id === 'windows') return <WindowsIcon />;
  return <BrowserIcon />;
};

export const Home: React.FC = () => {
  const [activeScreenId, setActiveScreenId] = useState<string>(showcaseScreens[0].id);
  const [openFaqIdx, setOpenFaqIdx] = useState<number | null>(0);
  const [webScreenshotError, setWebScreenshotError] = useState(false);

  const activeScreen =
    showcaseScreens.find((s) => s.id === activeScreenId) ?? showcaseScreens[0];

  const androidDownloadUrl =
    siteConfig.releases.androidPlayUrl || siteConfig.releases.androidApkUrl;
  const windowsDownloadUrl =
    siteConfig.releases.windowsStoreUrl || siteConfig.releases.windowsMsixUrl;

  return (
    <>
      {/* Hero Section */}
      <section className="hero">
        <div className="container hero-grid">
          <div>
            <span className="pill-badge">{siteConfig.positioning}</span>
            <h1 className="hero-title">Share files. Not your data.</h1>
            <p className="hero-copy">
              Move files between your nearby devices at the speed of your local
              network. No cloud uploads. No accounts. Just simple, direct sharing.
            </p>
            <div className="hero-actions">
              {androidDownloadUrl ? (
                <a
                  href={androidDownloadUrl}
                  className="btn btn-primary"
                  target="_blank"
                  rel="noopener noreferrer"
                >
                  <AndroidIcon size={18} />
                  Download for Android
                </a>
              ) : (
                <button
                  type="button"
                  className="btn btn-primary is-unavailable"
                  disabled
                  title="Android release package pending signing and publication"
                >
                  <AndroidIcon size={18} />
                  Android (Coming Soon)
                </button>
              )}

              {windowsDownloadUrl ? (
                <a
                  href={windowsDownloadUrl}
                  className="btn btn-secondary"
                  target="_blank"
                  rel="noopener noreferrer"
                >
                  <WindowsIcon size={18} />
                  Download for Windows
                </a>
              ) : (
                <button
                  type="button"
                  className="btn btn-secondary is-unavailable"
                  disabled
                  title="Windows MSIX / release build pending build toolchain completion"
                >
                  <WindowsIcon size={18} />
                  Windows (Coming Soon)
                </button>
              )}

              <a href="#how-it-works" className="btn btn-outline">
                <BrowserIcon size={18} />
                Explore SimpleShare Web
              </a>
            </div>
            <p className="hero-release-note">
              <strong>Simple Share Windows</strong> is now live on the Microsoft
              Store. Android Google Play release is in review—and Mac, iPhone,
              &amp; iPad work right now via{' '}
              <a
                href="#how-it-works"
                style={{ color: 'var(--primary-emerald)', fontWeight: 600 }}
              >
                SimpleShare Web
              </a>
              .
            </p>
          </div>

          <HeroGraphic />
        </div>
      </section>

      {/* Features */}
      <section className="section section-alt" id="features">
        <div className="container">
          <div className="section-header">
            <p className="section-eyebrow">Built for Direct Local Transfers</p>
            <h2 className="section-title">Everything stays on your network</h2>
            <p className="section-lead">
              SimpleShare pairs nearby devices directly over Wi-Fi, mobile
              hotspots, or USB tethering so files never pass through external
              servers.
            </p>
          </div>

          <div className="cards-three">
            <article className="card card-subtle">
              <div className="icon-box">
                <SpeedIcon />
              </div>
              <h3>Fast Transfers</h3>
              <p>
                Move files directly between devices using your local network,
                with chunked HTTP streaming, bounded worker concurrency, and
                resume support. Actual speed depends on your Wi-Fi and hardware.
              </p>
            </article>

            <article className="card card-subtle">
              <div className="icon-box">
                <OfflineIcon />
              </div>
              <h3>Offline Sharing</h3>
              <p>
                Share files over a reachable local network without requiring
                internet access, accounts, sign-ins, or external signaling
                servers.
              </p>
            </article>

            <article className="card card-subtle">
              <div className="icon-box">
                <PrivacyIcon />
              </div>
              <h3>Privacy Focused</h3>
              <p>
                Files are transferred locally rather than uploaded to cloud
                storage. Every transfer requires receiver approval and passes
                SHA-256 checksum verification over LAN HTTP.
              </p>
            </article>

            <article className="card card-subtle">
              <div className="icon-box">
                <DevicesIcon />
              </div>
              <h3>Cross-Platform</h3>
              <p>
                Built specifically for Android, Windows, and nearby browsers via
                SimpleShare Web so phones and desktops connect seamlessly.
              </p>
            </article>

            <article className="card card-subtle">
              <div className="icon-box">
                <FolderIcon />
              </div>
              <h3>Folder Sharing</h3>
              <p>
                Share individual files, multiple batches, and deeply nested
                folders while preserving their relative directory structure.
              </p>
            </article>

            <article className="card card-subtle">
              <div className="icon-box">
                <SparkIcon />
              </div>
              <h3>Simple Experience</h3>
              <p>
                Select. Connect. Share. Built-in QR pairing, clear progress
                metrics, safe filename conflict policies, and English &amp; Hindi
                language support.
              </p>
            </article>
          </div>
        </div>
      </section>

      {/* How It Works */}
      <section className="section" id="how-it-works">
        <div className="container">
          <div className="section-header">
            <p className="section-eyebrow">How It Works</p>
            <h2 className="section-title">Three steps to share locally</h2>
            <p className="section-lead">
              No cables required when you are on the same Wi-Fi or hotspot—and
              no installation needed on receiving devices when using SimpleShare
              Web.
            </p>
          </div>

          <div className="steps-grid">
            <article className="step-card">
              <div className="step-num">1</div>
              <h3>Open SimpleShare</h3>
              <p className="req-text" style={{ fontSize: '0.9375rem' }}>
                Launch SimpleShare on your Android or Windows devices connected
                to the same local network, hotspot, or USB tethering link.
              </p>
            </article>

            <article className="step-card">
              <div className="step-num">2</div>
              <h3>Select Files &amp; Peer</h3>
              <p className="req-text" style={{ fontSize: '0.9375rem' }}>
                Choose files, folders, or a short text/link snippet and pick an
                auto-discovered peer, scan a QR code, or enter a local IP.
              </p>
            </article>

            <article className="step-card">
              <div className="step-num">3</div>
              <h3>Approve &amp; Share</h3>
              <p className="req-text" style={{ fontSize: '0.9375rem' }}>
                The receiver reviews the file list, selects a conflict rule
                (rename, skip, or replace), and accepts the direct transfer.
              </p>
            </article>
          </div>

          <div className="browser-callout">
            <div>
              <h3>Share with Mac, iPhone, iPad &amp; browsers—no install needed</h3>
              <p>
                1. Connect your devices to the same Wi-Fi or hotspot.{' '}
                2. Open <strong>SimpleShare Web</strong> (on Home or{' '}
                <strong>Devices → Web Share</strong>) on Android or Windows—your
                exact <code>http://&lt;ip&gt;:&lt;port&gt;</code> URL (also shown on the{' '}
                <strong>Home</strong> card and <strong>Receive → Network Reachability</strong>),
                QR code, and 6-digit code appear right on screen.{' '}
                3. Open that link or scan the QR code in <strong>Safari</strong>,
                Chrome, or Edge on your Mac, iPhone, or iPad to send or receive files.
              </p>
            </div>
            <span className="pill-badge">Built-in LAN Web App</span>
          </div>
        </div>
      </section>

      {/* Platform Downloads */}
      <section className="section section-alt" id="downloads">
        <div className="container">
          <div className="section-header">
            <p className="section-eyebrow">Platforms &amp; Releases</p>
            <h2 className="section-title">Get SimpleShare</h2>
            <p className="section-lead">
              Official download links become active only after signed production
              packages are verified and published.
            </p>
          </div>

          <div className="cards-three">
            {platformReleases.map((platform) => {
              const hasPrimary = Boolean(platform.primaryUrl);
              const hasSecondary = Boolean(platform.secondaryUrl);
              return (
                <article key={platform.id} className="card download-card">
                  <div>
                    <div className="download-top">
                      <div className="icon-box" style={{ marginBottom: 0 }}>
                        {renderPlatformIcon(platform.id)}
                      </div>
                      <span className="version-pill">{platform.version}</span>
                    </div>

                    <h3 style={{ marginTop: 16 }}>{platform.name}</h3>
                    <p>{platform.description}</p>
                    <p className="req-text">
                      <strong>Requirements:</strong> {platform.requirements}
                    </p>

                    <ul className="release-list">
                      {platform.releaseNotes.map((note) => (
                        <li key={note}>{note}</li>
                      ))}
                    </ul>
                  </div>

                  <div>
                    {hasPrimary || hasSecondary ? (
                      <div className="download-actions">
                        {hasPrimary && (
                          <a
                            href={platform.primaryUrl}
                            className="btn btn-primary btn-sm"
                            target="_blank"
                            rel="noopener noreferrer"
                          >
                            {platform.primaryLabel}
                          </a>
                        )}
                        {hasSecondary && (
                          <a
                            href={platform.secondaryUrl}
                            className="btn btn-outline btn-sm"
                            target="_blank"
                            rel="noopener noreferrer"
                          >
                            {platform.secondaryLabel}
                          </a>
                        )}
                      </div>
                    ) : (
                      <div className="unavailable-note">
                        {platform.unavailableNote}
                      </div>
                    )}
                  </div>
                </article>
              );
            })}
          </div>
        </div>
      </section>

      {/* Showcase */}
      <section className="section" id="showcase">
        <div className="container">
          <div className="section-header">
            <p className="section-eyebrow">Product Walkthrough</p>
            <h2 className="section-title">Designed for clarity at every step</h2>
            <p className="section-lead">
              Explore SimpleShare’s actual implemented workflows across Android,
              Windows, and SimpleShare Web.
            </p>
          </div>

          <div className="showcase-tabs" role="tablist" aria-label="Application screens">
            {showcaseScreens.map((screen) => (
              <button
                key={screen.id}
                type="button"
                role="tab"
                aria-selected={screen.id === activeScreen.id}
                className={`showcase-tab${screen.id === activeScreen.id ? ' active' : ''}`}
                onClick={() => setActiveScreenId(screen.id)}
              >
                {screen.label}
              </button>
            ))}
          </div>

          <div className="showcase-panel" role="tabpanel">
            <div>
              <span className="pill-badge">{activeScreen.platformTag}</span>
              <h3
                style={{
                  fontSize: '1.45rem',
                  fontWeight: 700,
                  marginTop: 14,
                  marginBottom: 10,
                }}
              >
                {activeScreen.label}
              </h3>
              <p className="section-lead" style={{ fontSize: '1rem' }}>
                {activeScreen.summary}
              </p>
              <ul className="showcase-bullets">
                {activeScreen.details.map((item) => (
                  <li key={item}>{item}</li>
                ))}
              </ul>
            </div>

            <div className="showcase-preview-box">
              {activeScreen.id === 'web' && !webScreenshotError ? (
                <figure style={{ margin: 0 }}>
                  <img
                    src="/screenshots/simpleshare-web-live.png"
                    alt="Actual Chrome capture of the SimpleShare Web authenticated workspace"
                    className="showcase-screenshot"
                    onError={() => setWebScreenshotError(true)}
                  />
                  <figcaption className="req-text" style={{ marginTop: 10 }}>
                    Live SimpleShare Web UI rendered in Google Chrome against a
                    local host session.
                  </figcaption>
                </figure>
              ) : (
                <div>
                  <div
                    style={{
                      display: 'flex',
                      justifyContent: 'space-between',
                      alignItems: 'center',
                      borderBottom: '1px solid var(--border)',
                      paddingBottom: 12,
                      marginBottom: 14,
                    }}
                  >
                    <strong style={{ color: 'var(--deep-forest)' }}>
                      SimpleShare &bull; {activeScreen.label}
                    </strong>
                    <span className="version-pill">{activeScreen.platformTag}</span>
                  </div>
                  <div style={{ display: 'grid', gap: 10 }}>
                    {activeScreen.details.map((detail, idx) => (
                      <div
                        key={detail}
                        style={{
                          background: '#ffffff',
                          border: '1px solid var(--border)',
                          borderRadius: 10,
                          padding: '11px 14px',
                          fontSize: '0.875rem',
                          color: 'var(--text)',
                        }}
                      >
                        <strong style={{ color: 'var(--primary-emerald)' }}>
                          0{idx + 1}.{' '}
                        </strong>
                        {detail}
                      </div>
                    ))}
                  </div>
                  <p className="req-text" style={{ marginTop: 12 }}>
                    Interactive architecture preview reflecting implemented Flutter
                    and Kotlin modules. Signed Android &amp; Windows store
                    screenshots will be published after device release builds.
                  </p>
                </div>
              )}
            </div>
          </div>
        </div>
      </section>

      {/* FAQ */}
      <section className="section section-alt" id="faq">
        <div className="container" style={{ maxWidth: 840 }}>
          <div className="section-header">
            <p className="section-eyebrow">Frequently Asked Questions</p>
            <h2 className="section-title">Honest answers before you share</h2>
          </div>

          <div className="faq-list">
            {faqs.map((faq, idx) => {
              const isOpen = openFaqIdx === idx;
              return (
                <div key={faq.question} className="faq-item">
                  <button
                    type="button"
                    className="faq-trigger"
                    aria-expanded={isOpen}
                    onClick={() => setOpenFaqIdx(isOpen ? null : idx)}
                  >
                    <span>{faq.question}</span>
                    <ChevronIcon rotated={isOpen} />
                  </button>
                  {isOpen && <div className="faq-answer">{faq.answer}</div>}
                </div>
              );
            })}
          </div>
        </div>
      </section>

      {/* Voluntary Support / Donate */}
      <section className="section" id="donate">
        <div className="container" style={{ maxWidth: 920 }}>
          <DonateCard />
        </div>
      </section>
    </>
  );
};
