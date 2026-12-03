import React from 'react';
import { siteConfig } from '../data/siteConfig';

export const Terms: React.FC = () => {
  return (
    <>
      <section className="page-hero">
        <div className="container page-hero-inner">
          <span className="pill-badge">Legal Document</span>
          <h1>Terms &amp; Conditions</h1>
          <p className="section-lead">
            Terms governing use of the SimpleShare application, SimpleShare Web,
            and this promotional website.
          </p>
        </div>
      </section>

      <div className="legal-container">
        <div className="notice-box" role="note">
          <strong>Legal Review Notice:</strong> These Terms reflect
          SimpleShare’s actual software behavior and local-network architecture.
          Independent legal review is recommended before public store
          distribution.
        </div>

        <table className="placeholder-table">
          <tbody>
            <tr>
              <th>Publisher / Provider</th>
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
              <th>Governing Jurisdiction</th>
              <td>{siteConfig.jurisdiction}</td>
            </tr>
          </tbody>
        </table>

        <section className="legal-section">
          <h2>1. Acceptance of Terms</h2>
          <p>
            By downloading, installing, or using SimpleShare or accessing this
            website, you agree to these Terms &amp; Conditions. If you do not
            agree, do not use the software or website.
          </p>
        </section>

        <section className="legal-section">
          <h2>2. Description of SimpleShare</h2>
          <p>
            SimpleShare is an offline local-network file-sharing tool enabling
            direct peer-to-peer transfers across Android, Windows, and compatible
            local web browsers over Wi-Fi, mobile hotspots, Ethernet, and USB
            tethering.
          </p>
        </section>

        <section className="legal-section">
          <h2>3. Eligibility</h2>
          <p>
            You must be legally capable of agreeing to these terms under the
            laws applicable in your jurisdiction, or have consent from a parent
            or legal guardian where permitted.
          </p>
        </section>

        <section className="legal-section">
          <h2>4. Permitted Use</h2>
          <p>
            You may use SimpleShare for lawful personal, educational, or internal
            organizational file transfers between devices connected to networks
            you are authorized to use.
          </p>
        </section>

        <section className="legal-section">
          <h2>5. Prohibited Activities</h2>
          <p>You agree not to use SimpleShare to:</p>
          <ul>
            <li>
              Transmit malware, ransomware, exploits, or unauthorized material;
            </li>
            <li>
              Attempt unauthorized access to devices, ports, or browser sessions
              belonging to other people;
            </li>
            <li>
              Circumvent corporate, school, or network administrator security
              policies.
            </li>
          </ul>
        </section>

        <section className="legal-section">
          <h2>6. User Responsibility for Shared Files</h2>
          <p>
            You are solely responsible for verifying the target recipient device,
            inspecting incoming file names and sizes before accepting transfers,
            and choosing file-conflict behaviors (such as rename, skip, or
            replace).
          </p>
        </section>

        <section className="legal-section">
          <h2>7. File Ownership and Intellectual Property</h2>
          <p>
            SimpleShare claims zero ownership over any files you transfer. You
            represent that you own or hold lawful rights or licenses to share
            all content you transmit using SimpleShare.
          </p>
        </section>

        <section className="legal-section">
          <h2>8. Device Discovery and Network Requirements</h2>
          <p>
            Direct transfers require local IP reachability between devices.
            Certain routers, guest Wi-Fi networks with AP Isolation enabled,
            enterprise firewalls, VPN tunnels, or operating-system permissions
            can prevent discovery or transfer connections.
          </p>
        </section>

        <section className="legal-section">
          <h2>9. Receiver Approval</h2>
          <p>
            By default, SimpleShare requires explicit receiver confirmation for
            incoming transfers and pairing attempts. If you explicitly opt into
            trusted fast-accept settings for a paired peer, you assume full
            responsibility for transfers received from that device.
          </p>
        </section>

        <section className="legal-section">
          <h2>10. Security and Encryption Limitations</h2>
          <p>
            SimpleShare implements random scoped access tokens, Host/Origin/CSRF
            safeguards on SimpleShare Web, path validation, and SHA-256 file
            verification. However, current local transfers operate over
            unencrypted LAN HTTP to support standard browsers without TLS
            certificate installation. Do not rely on SimpleShare for transport-layer
            encryption across untrusted shared Wi-Fi networks, and understand that
            no software offers absolute security.
          </p>
        </section>

        <section className="legal-section">
          <h2>11. Data Loss and Transfer Interruption</h2>
          <p>
            Network drops, battery optimization, device sleep, low disk space,
            or application termination can interrupt transfers. SimpleShare does
            not guarantee uninterrupted transfers or act as a backup service.
            Maintain independent backups of important files.
          </p>
        </section>

        <section className="legal-section">
          <h2>12. Application Availability</h2>
          <p>
            Features, platform builds, and promotional download links may be
            modified, suspended, or discontinued without prior notice.
          </p>
        </section>

        <section className="legal-section">
          <h2>13. Third-Party Components</h2>
          <p>
            SimpleShare relies on operating-system services (Android Storage
            Access Framework, Windows CNG/Win32 APIs, and local browsers) whose
            behavior is governed by their respective vendors.
          </p>
        </section>

        <section className="legal-section">
          <h2>14. Open-Source Licenses</h2>
          <p>
            Third-party open-source packages bundled with SimpleShare remain
            subject to their respective open-source licenses.
          </p>
        </section>

        <section className="legal-section">
          <h2>15. Software Updates</h2>
          <p>
            Updates may add features, patch security issues, or modify local
            protocols between versions.
          </p>
        </section>

        <section className="legal-section">
          <h2>16. Disclaimer of Warranties</h2>
          <p>
            TO THE MAXIMUM EXTENT PERMITTED BY APPLICABLE LAW, SIMPLESHARE AND
            THIS WEBSITE ARE PROVIDED “AS IS” AND “AS AVAILABLE,” WITHOUT
            WARRANTIES OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING IMPLIED
            WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE, OR
            NON-INFRINGEMENT.
          </p>
        </section>

        <section className="legal-section">
          <h2>17. Limitation of Liability</h2>
          <p>
            TO THE EXTENT PERMITTED BY APPLICABLE LAW,{' '}
            <strong>{siteConfig.publisherName}</strong> SHALL NOT BE
            LIABLE FOR ANY INDIRECT, INCIDENTAL, SPECIAL, CONSEQUENTIAL, OR
            PUNITIVE DAMAGES, OR LOSS OF DATA OR PROFITS, ARISING FROM USE OF
            SIMPLESHARE OR TRANSFER INTERRUPTIONS. WHERE LIABILITY CANNOT BE
            EXCLUDED BY STATUTE, LIABILITY IS LIMITED TO THE MINIMUM EXTENT
            PERMITTED BY APPLICABLE LAW.
          </p>
        </section>

        <section className="legal-section">
          <h2>18. Indemnity</h2>
          <p>
            To the extent permitted by law, you agree to indemnify{' '}
            <strong>{siteConfig.publisherName}</strong> against third-party
            claims arising from unlawful files you share or misuse of the
            software in violation of these Terms.
          </p>
        </section>

        <section className="legal-section">
          <h2>19. Suspension or Termination</h2>
          <p>
            You may stop using SimpleShare and uninstall it at any time. Your
            right to use the software terminates automatically if you breach
            applicable terms.
          </p>
        </section>

        <section className="legal-section">
          <h2>20. Changes to Terms</h2>
          <p>
            Updated Terms will be posted on this page with an updated effective
            date. Continued use after changes indicates acceptance.
          </p>
        </section>

        <section className="legal-section">
          <h2>21. Governing Law and Jurisdiction</h2>
          <p>
            These Terms are governed by the laws of{' '}
            <strong>{siteConfig.jurisdiction}</strong>, subject to mandatory consumer
            protection rights in your place of residence.
          </p>
        </section>

        <section className="legal-section">
          <h2>22. Contact Details</h2>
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
