import React from 'react';

export const HeroGraphic: React.FC = () => {
  return (
    <div className="hero-visual-card">
      <svg
        className="hero-svg"
        viewBox="0 0 520 330"
        role="img"
        aria-label="Illustration of an Android phone transferring files directly to a Windows PC over local Wi-Fi"
      >
        <rect x="0" y="0" width="520" height="330" rx="16" fill="#F8FAF8" />

        {/* Local LAN Bridge */}
        <path
          d="M174 166 C230 166, 232 166, 286 166"
          stroke="#087A46"
          strokeWidth="3"
          strokeDasharray="6 6"
          fill="none"
        />
        <circle cx="230" cy="166" r="24" fill="#E7F5ED" stroke="#0DAA65" strokeWidth="1.5" />
        <image href="/logo/simpleshare-logo.png" x="215" y="151" width="30" height="30" />
        <rect x="176" y="200" width="108" height="24" rx="12" fill="#E7F5ED" />
        <text x="230" y="216" textAnchor="middle" fontSize="11" fontWeight="700" fill="#06452D">
          Direct LAN Link
        </text>

        {/* Android Device */}
        <g transform="translate(28, 42)">
          <rect x="0" y="0" width="136" height="246" rx="22" fill="#06452D" />
          <rect x="7" y="10" width="122" height="226" rx="16" fill="#FFFFFF" />
          <rect x="44" y="16" width="48" height="6" rx="3" fill="#E5EBE6" />
          <text x="20" y="46" fontSize="11" fontWeight="700" fill="#17251D">
            SimpleShare
          </text>
          <text x="20" y="61" fontSize="9.5" fill="#718078">
            Android Sender
          </text>
          <rect x="18" y="76" width="100" height="44" rx="9" fill="#E7F5ED" />
          <text x="28" y="95" fontSize="9.5" fontWeight="700" fill="#06452D">
            2 items queued
          </text>
          <text x="28" y="109" fontSize="8.5" fill="#087A46">
            Folder + Archive
          </text>
          <rect x="18" y="132" width="100" height="38" rx="9" fill="#F8FAF8" stroke="#E5EBE6" />
          <text x="28" y="149" fontSize="8.5" fontWeight="600" fill="#17251D">
            Workstation PC
          </text>
          <text x="28" y="161" fontSize="8" fill="#718078">
            192.168.1.24 • Paired
          </text>
          <rect x="18" y="186" width="100" height="30" rx="8" fill="#087A46" />
          <text x="68" y="205" textAnchor="middle" fontSize="10" fontWeight="700" fill="#FFFFFF">
            Send Now
          </text>
        </g>

        {/* Windows Desktop Window */}
        <g transform="translate(292, 54)">
          <rect x="0" y="0" width="202" height="194" rx="14" fill="#FFFFFF" stroke="#CFD9D2" strokeWidth="1.5" />
          <path d="M0 14 Q0 0 14 0 H188 Q202 0 202 14 V32 H0 Z" fill="#06452D" />
          <circle cx="16" cy="16" r="4" fill="#0DAA65" />
          <text x="28" y="20" fontSize="10.5" fontWeight="700" fill="#FFFFFF">
            SimpleShare — Windows
          </text>

          {/* Nav rail strip */}
          <rect x="8" y="40" width="38" height="142" rx="8" fill="#F1F6F3" />
          <rect x="14" y="50" width="26" height="18" rx="5" fill="#E7F5ED" />
          <rect x="14" y="76" width="26" height="18" rx="5" fill="#FFFFFF" />

          {/* Incoming Consent + Progress */}
          <text x="58" y="58" fontSize="10.5" fontWeight="700" fill="#17251D">
            Receiving Approved
          </text>
          <text x="58" y="72" fontSize="8.5" fill="#718078">
            SHA-256 verification active
          </text>
          <rect x="58" y="84" width="130" height="8" rx="4" fill="#E7F5ED" />
          <rect x="58" y="84" width="96" height="8" rx="4" fill="#087A46" />
          <text x="58" y="108" fontSize="8.5" fontWeight="600" fill="#087A46">
            74% • Local Wi-Fi Transfer
          </text>

          <rect x="58" y="122" width="130" height="52" rx="8" fill="#F8FAF8" stroke="#E5EBE6" />
          <text x="68" y="140" fontSize="8.5" fontWeight="700" fill="#17251D">
            Conflict Policy: Rename
          </text>
          <text x="68" y="154" fontSize="8" fill="#718078">
            Saved to Downloads/SimpleShare
          </text>
        </g>

        {/* Browser Pill */}
        <g transform="translate(300, 264)">
          <rect x="0" y="0" width="186" height="32" rx="16" fill="#FFFFFF" stroke="#E5EBE6" />
          <circle cx="18" cy="16" r="5" fill="#0DAA65" />
          <text x="32" y="20" fontSize="9.5" fontWeight="600" fill="#17251D">
            Or scan QR in Chrome / Edge
          </text>
        </g>
      </svg>
    </div>
  );
};
