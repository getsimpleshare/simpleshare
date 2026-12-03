import React from 'react';
import { DonateCard } from '../components/DonateCard';
import { siteConfig } from '../data/siteConfig';

export const About: React.FC = () => {
  return (
    <>
      <section className="page-hero">
        <div className="container page-hero-inner">
          <span className="pill-badge">About SimpleShare</span>
          <h1>Direct local file sharing without cloud detours</h1>
          <p className="section-lead">
            SimpleShare is built around one simple idea: sharing files between
            your devices should be fast, straightforward, and private.
          </p>
        </div>
      </section>

      <div className="legal-container">
        <section className="legal-section">
          <h2>What SimpleShare Is</h2>
          <p>
            SimpleShare is a cross-platform local-network file sharing
            application for <strong>Android</strong>, <strong>Windows</strong>,
            and nearby web browsers via <strong>SimpleShare Web</strong>. It
            lets people send single files, nested folders, or short text and
            link snippets across local Wi-Fi, mobile hotspots, and USB
            tethering without creating accounts or uploading files to external
            servers.
          </p>
        </section>

        <section className="legal-section">
          <h2>Why It Exists &amp; The Problem It Solves</h2>
          <p>
            Moving photos, documents, or large project folders between a phone
            and a PC often pushes users toward slow cables, messaging apps that
            recompress media, or cloud drives that upload data to the internet
            just to send it across a desk. SimpleShare eliminates those round
            trips by keeping discovery, approval, and byte streaming strictly
            within the local network you already control.
          </p>
        </section>

        <section className="legal-section">
          <h2>Core Philosophy</h2>
          <ul>
            <li>
              <strong>Local first:</strong> Transfers run between participating
              peers without accounts, logins, ads, or cloud storage dependencies.
            </li>
            <li>
              <strong>Explicit consent:</strong> Receivers inspect incoming file
              manifests, sizes, and conflict policies before approving any
              transfer.
            </li>
            <li>
              <strong>Integrity before completion:</strong> Incoming files write
              to temporary staging files and are promoted only after SHA-256
              digest checks match.
            </li>
            <li>
              <strong>Browser reachability:</strong> Even if a second device
              lacks the app, SimpleShare hosts SimpleShare Web locally so
              Chrome or Edge can connect over LAN.
            </li>
          </ul>
        </section>

        <section className="legal-section">
          <h2>How Local Sharing Works</h2>
          <ul>
            <li>
              <strong>Discovery:</strong> Native apps advertise presence using
              UDP multicast (<code>239.255.42.99:45454</code>), subnet UDP
              broadcast, and two-way HTTP registration fallback (
              <code>POST /api/v1/register</code>), plus QR codes and manual IP
              pairing.
            </li>
            <li>
              <strong>Direct Streaming:</strong> Once accepted, files stream over
              local HTTP using chunked I/O, persistent keep-alive connections,
              bounded concurrency, and byte-offset resume support.
            </li>
            <li>
              <strong>Browser Companion:</strong> SimpleShare Web serves static
              HTML/CSS/JavaScript directly from the Android or Windows host app
              and authenticates browsers via single-use QR tokens or a 6-digit
              code.
            </li>
          </ul>
        </section>

        <section className="legal-section">
          <h2>Supported Platforms &amp; Future Direction</h2>
          <p>
            SimpleShare currently targets <strong>Android</strong>,{' '}
            <strong>Windows (x64)</strong>, and{' '}
            <strong>SimpleShare Web (Chrome &amp; Edge)</strong>. Planned
            engineering improvements include completing production signing and
            store packaging for Android and Windows, and adding pinned-certificate
            TLS transport encryption for paired native-to-native peers while
            keeping browser compatibility effortless.
          </p>
        </section>

        <section className="legal-section">
          <h2>Engineering Verification &amp; Transparency</h2>
          <p>
            To keep technical claims verifiable, all architectural and
            performance notes published on this site reflect audited repository
            behavior rather than marketing estimates:
          </p>
          <ul>
            <li>
              <strong>Maintainer &amp; Editorial Ownership:</strong> Maintained
              by <strong>{siteConfig.publisherName}</strong> ({siteConfig.postalAddress})
              under the Apache-2.0 license. Last editorial &amp; compliance
              review: <strong>{siteConfig.lastUpdatedDate}</strong>.
            </li>
            <li>
              <strong>Automated Verification:</strong> Core protocol, transfer
              state machine, and UI integration checks cover 56/56 Flutter unit
              and widget tests alongside automated Chrome and Microsoft Edge
              browser-flow verification.
            </li>
            <li>
              <strong>Measured Loopback Benchmark:</strong> Streaming a 1 GiB
              local transfer completed at 132.01 MB/s with 198.7 MB peak resident
              memory (measured on local loopback hardware).
            </li>
            <li>
              <strong>Storage &amp; Transport Disclosures:</strong> Android
              storage writes use scoped Storage Access Framework (SAF) APIs
              without requesting broad all-files access. Local LAN HTTP
              transfers are cleartext on the trusted local subnet today and
              require explicit receiver approval before transfer starts;
              pinned-certificate TLS and signed Windows/Android store binaries
              remain on the engineering roadmap.
            </li>
          </ul>
        </section>

        <section className="legal-section">
          <h2>Publisher &amp; Project Links</h2>
          <ul>
            <li>
              <strong>Publisher:</strong> {siteConfig.publisherName} (
              {siteConfig.postalAddress})
            </li>
            <li>
              <strong>Source Repository:</strong>{' '}
              {siteConfig.githubUrl ? (
                <a
                  href={siteConfig.githubUrl}
                  target="_blank"
                  rel="noopener noreferrer"
                  style={{ color: 'var(--primary-emerald)', fontWeight: 600 }}
                >
                  {siteConfig.githubUrl}
                </a>
              ) : (
                'Pending public repository release'
              )}
            </li>
            <li>
              <strong>Contact:</strong>{' '}
              <a
                href={`mailto:${siteConfig.contactEmail}`}
                style={{ color: 'var(--primary-emerald)', fontWeight: 600 }}
              >
                {siteConfig.contactEmail}
              </a>
            </li>
          </ul>
        </section>

        <section className="legal-section" id="donate">
          <h2>Support SimpleShare</h2>
          <DonateCard compact />
        </section>
      </div>
    </>
  );
};
