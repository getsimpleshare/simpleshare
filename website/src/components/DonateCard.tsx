import React, { useState } from 'react';
import { siteConfig } from '../data/siteConfig';

interface DonateCardProps {
  compact?: boolean;
}

export const DonateCard: React.FC<DonateCardProps> = ({ compact = false }) => {
  const [copied, setCopied] = useState(false);

  const handleCopy = async () => {
    const text = siteConfig.donation.upiId;
    try {
      await navigator.clipboard.writeText(text);
    } catch {
      const textarea = document.createElement('textarea');
      textarea.value = text;
      textarea.style.position = 'fixed';
      textarea.style.opacity = '0';
      document.body.appendChild(textarea);
      textarea.select();
      document.execCommand('copy');
      document.body.removeChild(textarea);
    }
    setCopied(true);
    window.setTimeout(() => setCopied(false), 2200);
  };

  return (
    <div
      className="card"
      style={{
        background: compact ? 'var(--surface)' : 'var(--bg)',
        display: 'flex',
        flexDirection: compact ? 'column' : 'row',
        alignItems: compact ? 'flex-start' : 'center',
        justifyContent: 'space-between',
        gap: 20,
        flexWrap: 'wrap',
      }}
    >
      <div style={{ maxWidth: 560 }}>
        <span className="pill-badge">Optional Contribution</span>
        <h3 style={{ marginTop: 12, fontSize: '1.2rem' }}>
          Support SimpleShare Development
        </h3>
        <p style={{ marginTop: 6 }}>
          SimpleShare is built with zero ads, subscriptions, or user tracking.
          Voluntary UPI contributions help cover device testing and ongoing
          maintenance.
        </p>
      </div>

      <div
        style={{
          display: 'flex',
          flexDirection: 'column',
          gap: 10,
          alignItems: compact ? 'flex-start' : 'flex-end',
        }}
      >
        <div
          style={{
            display: 'inline-flex',
            alignItems: 'center',
            gap: 10,
            background: 'var(--surface)',
            border: '1px solid var(--border-strong)',
            borderRadius: 10,
            padding: '8px 12px',
          }}
        >
          <span
            style={{
              fontSize: '0.8125rem',
              color: 'var(--text-secondary)',
              fontWeight: 600,
            }}
          >
            UPI ID
          </span>
          <code
            style={{
              fontSize: '0.9375rem',
              fontWeight: 700,
              color: 'var(--deep-forest)',
            }}
          >
            {siteConfig.donation.upiId}
          </code>
        </div>

        <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
          <button
            type="button"
            className="btn btn-primary btn-sm"
            onClick={handleCopy}
          >
            {copied ? 'UPI ID Copied' : 'Copy UPI ID'}
          </button>
          <a
            href={siteConfig.donation.upiLink}
            className="btn btn-secondary btn-sm"
          >
            Open UPI App
          </a>
        </div>
      </div>
    </div>
  );
};
