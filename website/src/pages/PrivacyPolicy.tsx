import React from 'react';
import { siteConfig } from '../data/siteConfig';

export const PrivacyPolicy: React.FC = () => {
  return (
    <>
      <section className="page-hero">
        <div className="container page-hero-inner">
          <span className="pill-badge">Legal Document</span>
          <h1>Privacy Policy</h1>
          <p className="section-lead">
            Accurate disclosure of how the SimpleShare application and this
            promotional website process technical, network, and device data.
          </p>
        </div>
      </section>

      <div className="legal-container">
        <div className="notice-box" role="note">
          <strong>Legal Disclosure Notice:</strong> This policy reflects
          SimpleShare’s actual implementation and prepares disclosures aligned
          with India’s{' '}
          <strong>Digital Personal Data Protection Act, 2023 (DPDPA)</strong>.
          Independent legal review is still recommended prior to commercial or
          app-store distribution.
        </div>

        <table className="placeholder-table">
          <tbody>
            <tr>
              <th>Publisher / Data Fiduciary</th>
              <td>{siteConfig.publisherName}</td>
            </tr>
            <tr>
              <th>Contact Email</th>
              <td>
                <a
                  href={`mailto:${siteConfig.contactEmail}`}
                  style={{ color: 'var(--primary-emerald)', fontWeight: 600 }}
                >
                  {siteConfig.contactEmail}
                </a>
              </td>
            </tr>
            <tr>
              <th>Postal Address</th>
              <td>{siteConfig.postalAddress}</td>
            </tr>
            <tr>
              <th>Effective Date</th>
              <td>{siteConfig.effectiveDate}</td>
            </tr>
            <tr>
              <th>Last Updated Date</th>
              <td>{siteConfig.lastUpdatedDate}</td>
            </tr>
            <tr>
              <th>Jurisdiction</th>
              <td>{siteConfig.jurisdiction}</td>
            </tr>
          </tbody>
        </table>

        <section className="legal-section">
          <h2>1. Introduction</h2>
          <p>
            This Privacy Policy describes how <strong>SimpleShare</strong> (the
            Android and Windows peer-to-peer file-sharing application, including
            its locally hosted SimpleShare Web interface) and this separate{' '}
            <strong>promotional website</strong> handle information. SimpleShare
            is designed for offline local-network transfers without cloud storage
            or mandatory user accounts.
          </p>
        </section>

        <section className="legal-section">
          <h2>2. Scope of the Policy</h2>
          <p>This policy applies separately to:</p>
          <ul>
            <li>
              <strong>The SimpleShare Native &amp; Browser-Sharing Application:</strong>{' '}
              software running directly on your Android or Windows devices and
              across your local area network.
            </li>
            <li>
              <strong>The SimpleShare Promotional Website:</strong> this
              informational website hosted publicly on web infrastructure.
            </li>
          </ul>
        </section>

        <section className="legal-section">
          <h2>3. Information Processed by the Application</h2>
          <p>
            SimpleShare does not upload files, device identities, or transfer
            logs to publisher-operated servers. All operational data is processed
            strictly locally on your devices or directly between participating
            devices on the same reachable local network.
          </p>
        </section>

        <section className="legal-section">
          <h2>4. Device Discovery Information</h2>
          <p>
            To locate nearby peers, SimpleShare broadcasts and exchanges local
            discovery packets via UDP multicast, subnet UDP broadcast, and
            optional two-way HTTP registration containing your configured device
            alias, randomly generated device ID, platform type (Android or
            Windows), local HTTP port, and protocol capability flags.
          </p>
        </section>

        <section className="legal-section">
          <h2>5. File Transfer Information</h2>
          <p>
            When you initiate a file, folder, or text transfer, SimpleShare sends
            transfer metadata (transfer ID, relative file paths, file sizes, MIME
            types, SHA-256 integrity hashes, and optional sender device name) and
            raw file or UTF-8 text payloads directly to the recipient device you
            select. Clipboard text is read only when you explicitly tap a Paste
            action.
          </p>
        </section>

        <section className="legal-section">
          <h2>6. Local Device Identity</h2>
          <p>
            SimpleShare stores a locally generated device ID, user-editable
            device alias, and application preferences using local platform
            storage (<code>shared_preferences</code>). You can rename or reset
            device settings at any time.
          </p>
        </section>

        <section className="legal-section">
          <h2>7. Temporary Pairing Information</h2>
          <p>
            QR pairing, manual IP pairing, and transfer offers generate
            short-lived, cryptographically random tokens (such as QR secrets,
            <code>offerSecret</code>, and <code>uploadToken</code>) held in
            memory for authentication between the two participating devices and
            revoked when expired, declined, completed, or cancelled. Paired
            peer records (device ID, alias, platform, last IP/port, favorite
            flag, and explicit trust preference) persist locally so you can
            reconnect later until you forget or remove the device.
          </p>
        </section>

        <section className="legal-section">
          <h2>8. Browser-Sharing Sessions (SimpleShare Web)</h2>
          <p>
            When you enable Browser Sharing, your device’s local HTTP server
            issues single-use QR bootstrap tokens, a temporary 6-digit fallback
            code, a bearer client token, and a CSRF token. Connected browsers
            keep their active session credentials only in browser{' '}
            <code>sessionStorage</code> until the tab closes, you disconnect,
            the TTL expires, or you stop the Browser Sharing host session.
          </p>
        </section>

        <section className="legal-section">
          <h2>9. Transfer History</h2>
          <p>
            SimpleShare stores a local summary of completed, failed, cancelled,
            or declined transfers (file names, counts, total byte sizes,
            timestamps, direction, and peer device name) on your device so you
            can inspect past activity. Transfer history never leaves your device
            and can be cleared directly inside the application.
          </p>
        </section>

        <section className="legal-section">
          <h2>10. File Storage and Destination Selection</h2>
          <p>
            Received files are written first to temporary{' '}
            <code>.simpleshare.part</code> staging files inside your selected
            destination directory (your chosen Storage Access Framework folder
            on Android, or chosen/Downloads folder on Windows) and promoted only
            after size and SHA-256 verification succeed. Failed/cancelled staging
            files are deleted immediately, and stale staging files older than
            six hours are cleaned automatically.
          </p>
        </section>

        <section className="legal-section">
          <h2>11. Network Information</h2>
          <p>
            SimpleShare reads local network interface details (private IPv4
            addresses, subnet masks, and adapter types such as Wi-Fi, hotspot,
            Ethernet, or USB tethering) solely to bind the local server and
            identify reachable peers on the same subnet.
          </p>
        </section>

        <section className="legal-section">
          <h2>12. Permissions Used by Android and Windows</h2>
          <ul>
            <li>
              <strong>Android:</strong> <code>INTERNET</code>,{' '}
              <code>ACCESS_NETWORK_STATE</code>, <code>ACCESS_WIFI_STATE</code>,{' '}
              <code>CHANGE_WIFI_MULTICAST_STATE</code> (for local sockets and
              multicast discovery), <code>CAMERA</code> (requested strictly when
              opening the QR scanner), <code>FOREGROUND_SERVICE</code>,{' '}
              <code>FOREGROUND_SERVICE_DATA_SYNC</code>,{' '}
              <code>POST_NOTIFICATIONS</code>, and <code>WAKE_LOCK</code> (for
              active transfers). File access uses the Android Storage Access
              Framework without broad <code>READ/WRITE/MANAGE_EXTERNAL_STORAGE</code>{' '}
              permissions.
            </li>
            <li>
              <strong>Windows:</strong> Designed for unpackaged private-network
              communication or packaged MSIX{' '}
              <code>privateNetworkClientServer</code> capability (without{' '}
              <code>internetClient</code>), optional per-user startup entry in{' '}
              <code>HKCU\Software\Microsoft\Windows\CurrentVersion\Run</code>,
              and local filesystem access to paths selected by the user.
            </li>
          </ul>
        </section>

        <section className="legal-section">
          <h2>13. Website Access and Server Logs</h2>
          <p>
            Unlike the offline application, this promotional website is served
            over the internet by a static hosting provider. When you load pages
            or download assets from this website, the hosting infrastructure may
            automatically record standard technical server logs—such as your IP
            address, timestamp, requested URL, user-agent string, and HTTP
            referrer—to operate, secure, and deliver the site.
          </p>
        </section>

        <section className="legal-section">
          <h2>14. Cookies and Analytics</h2>
          <p>
            No analytics SDKs, advertising trackers, or marketing cookies are
            embedded inside the SimpleShare native application or local
            SimpleShare Web tool. On this public promotional website,{' '}
            <strong>Vercel Web Analytics</strong> and{' '}
            <strong>Vercel Speed Insights</strong> are enabled to measure
            aggregate, cookie-free page traffic and Core Web Vitals performance
            metrics, alongside a static Google Search Console verification tag.
            If hosting infrastructure uses strictly necessary operational tokens
            (such as DDoS mitigation), consult Vercel’s privacy documentation.
          </p>
        </section>

        <section className="legal-section">
          <h2>15. Third-Party Services and Dependencies</h2>
          <p>SimpleShare includes open-source client-side packages and web-host tooling:</p>
          <ul>
            <li>
              <strong>Flutter Application Dependencies:</strong> Flutter SDK,{' '}
              <code>flutter_localizations</code>, <code>flutter_riverpod</code>,{' '}
              <code>shared_preferences</code>, <code>qr_flutter</code>,{' '}
              <code>mobile_scanner</code>, <code>crypto</code>, <code>path</code>,{' '}
              <code>file_picker</code>, and <code>desktop_drop</code>. None of
              these packages transmit telemetry to SimpleShare servers.
            </li>
            <li>
              <strong>Promotional Website Dependencies:</strong> React, React
              DOM, <code>@vercel/analytics</code>, and{' '}
              <code>@vercel/speed-insights</code>.
            </li>
            <li>
              <strong>Distribution &amp; Hosting Platforms:</strong> Hosted on
              Vercel (`website/`) and, when published, Google Play, Microsoft
              Store, or GitHub Releases under their own independent privacy
              policies.
            </li>
          </ul>
        </section>

        <section className="legal-section">
          <h2>16. Data Sharing and Disclosure</h2>
          <p>
            We do not sell, rent, or trade user data. Within the application,
            data is transmitted solely to the peer devices or local browser
            sessions you authorize on your local network.
          </p>
        </section>

        <section className="legal-section">
          <h2>17. Data Retention</h2>
          <p>
            Local preferences, paired devices, and transfer history remain on
            your device until you clear history, unpair devices, revoke browser
            sessions, or uninstall the app. Website hosting logs are retained
            according to the configured hosting provider’s retention schedule.
          </p>
        </section>

        <section className="legal-section">
          <h2>18. Security Measures</h2>
          <p>
            SimpleShare enforces explicit consent dialogs, scoped short-lived
            random tokens, constant-time token checks, Host/Origin/CSRF rules
            on SimpleShare Web, symlink-safe path traversal validation, and
            SHA-256 verification. Note that current local transfers run over
            unencrypted LAN HTTP to preserve zero-certificate local browser and
            device compatibility; therefore, only use SimpleShare on trusted
            private networks.
          </p>
        </section>

        <section className="legal-section">
          <h2>19. Children’s Privacy</h2>
          <p>
            SimpleShare is a general-purpose file-transfer utility and does not
            knowingly collect personal data from children under applicable laws,
            including individuals below 18 years of age under India’s DPDPA
            2023.
          </p>
        </section>

        <section className="legal-section">
          <h2>20. User Rights and Data Deletion (Including DPDPA 2023)</h2>
          <p>
            Because application data resides locally on your devices, you can
            directly inspect, export, modify aliases/folders, forget paired
            devices, clear recent/transfer history, or uninstall the app to
            remove all app-stored records. With respect to any technical data
            processed via this promotional website or support correspondence,
            where the Digital Personal Data Protection Act, 2023 (India) or other
            applicable privacy laws grant rights of access, correction, erasure,
            or grievance redressal, contact{' '}
            <strong>{siteConfig.contactEmail}</strong>.
          </p>
        </section>

        <section className="legal-section">
          <h2>21. International Use</h2>
          <p>
            Local transfers occur strictly within your physical local network.
            Accessing this public promotional website or app-store listings may
            involve infrastructure outside your country depending on your
            configured web host and app store.
          </p>
        </section>

        <section className="legal-section">
          <h2>22. Changes to This Policy</h2>
          <p>
            Updates to this Privacy Policy will be posted on this page with an
            updated revision date before taking effect.
          </p>
        </section>

        <section className="legal-section">
          <h2>23. Contact Information</h2>
          <p>
            Publisher: <strong>{siteConfig.publisherName}</strong>
            <br />
            Email:{' '}
            <a
              href={`mailto:${siteConfig.contactEmail}`}
              style={{ color: 'var(--primary-emerald)', fontWeight: 600 }}
            >
              {siteConfig.contactEmail}
            </a>
            <br />
            Address: <strong>{siteConfig.postalAddress}</strong>
          </p>
        </section>
      </div>
    </>
  );
};
