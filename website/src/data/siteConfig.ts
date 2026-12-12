export interface PlatformReleaseInfo {
  id: 'android' | 'windows' | 'browser';
  name: string;
  subtitle: string;
  version: string;
  requirements: string;
  description: string;
  primaryUrl: string;
  primaryLabel: string;
  secondaryUrl: string;
  secondaryLabel: string;
  unavailableNote: string;
  releaseNotes: string[];
}

export interface FaqItem {
  question: string;
  answer: string;
}

export interface ShowcaseScreen {
  id: string;
  label: string;
  platformTag: string;
  summary: string;
  details: string[];
}

const trimEnv = (val: string | undefined): string => (val ?? '').trim();

export const siteConfig = {
  productName: 'SimpleShare',
  tagline: 'Share freely. Connect directly.',
  positioning: 'Fast. Private. Offline.',
  publisherName: 'Abhay Kushwaha // SimpleShare',
  postalAddress: 'Kanpur, Uttar Pradesh',
  effectiveDate: '15 December 2026',
  lastUpdatedDate: '15 December 2026',
  jurisdiction: 'India (Courts at Kanpur Nagar, Uttar Pradesh)',
  siteUrl: trimEnv(import.meta.env.VITE_SITE_URL) || 'https://simplessapp.vercel.app',
  githubUrl:
    trimEnv(import.meta.env.VITE_GITHUB_URL) || 'https://github.com/getsimpleshare',
  contactEmail:
    trimEnv(import.meta.env.VITE_CONTACT_EMAIL) || 'mauryaabhay518@gmail.com',
  appVersion: '1.0.3+4',
  androidPackageId: 'com.simpleshare.simpleshare',
  donation: {
    upiId: 'developers0@ptyes',
    upiLink: 'upi://pay?pa=developers0@ptyes&pn=SimpleShare&cu=INR',
  },
  releases: {
    androidPlayUrl:
      trimEnv(import.meta.env.VITE_ANDROID_PLAY_URL) ||
      'https://play.google.com/store/apps/details?id=com.simpleshare.simpleshare&pcampaignid=web_share',
    androidApkUrl: trimEnv(import.meta.env.VITE_ANDROID_APK_URL),
    windowsStoreUrl:
      trimEnv(import.meta.env.VITE_WINDOWS_STORE_URL) ||
      'https://apps.microsoft.com/detail/9PM1BXZWPVR7?hl=en-us&gl=IN&ocid=pdpshare',
    windowsMsixUrl: trimEnv(import.meta.env.VITE_WINDOWS_MSIX_URL),
  },
} as const;

export const platformReleases: PlatformReleaseInfo[] = [
  {
    id: 'android',
    name: 'Android',
    subtitle: 'Android phones & tablets',
    version: '1.0.3+4',
    requirements: 'Android SDK target / SAF storage support • Camera permission optional (QR scan only)',
    description:
      'Discover Windows and Android peers over local Wi-Fi, hotspot, or USB tethering, share directly from Android’s system Share Sheet, and auto-save to Downloads/SimpleShare or any chosen folder.',
    primaryUrl: siteConfig.releases.androidPlayUrl,
    primaryLabel: 'Google Play',
    secondaryUrl: siteConfig.releases.androidApkUrl,
    secondaryLabel: 'Signed APK / AAB',
    unavailableNote: 'Coming soon — awaiting production keystore signing and Google Play release.',
    releaseNotes: [
      'Automatic Downloads/SimpleShare folder with optional custom SAF folder picking',
      'Friendly auto-generated fruit display names + responsive fit for every phone screen',
      'Foreground sync notification with WakeLock & MulticastLock + English & Hindi UI',
    ],
  },
  {
    id: 'windows',
    name: 'Windows',
    subtitle: 'Windows 10 / 11 desktop (x64)',
    version: '1.0.0',
    requirements: 'Windows 10 / 11 (x64) • Private network profile allowed in Windows Defender Firewall',
    description:
      'Full desktop experience with NavigationRail layout, File Explorer drag-and-drop, hardware-accelerated Windows CNG SHA-256 verification, and keyboard shortcuts (Ctrl+1–5, F5).',
    primaryUrl: siteConfig.releases.windowsStoreUrl,
    primaryLabel: 'Microsoft Store',
    secondaryUrl: siteConfig.releases.windowsMsixUrl,
    secondaryLabel: 'MSIX Package',
    unavailableNote: 'Coming soon — awaiting desktop C++ build toolchain completion and package signing.',
    releaseNotes: [
      'Windows CNG (bcrypt.dll) SHA-256 verification + 512 KiB buffered staging I/O',
      'Host SimpleShare Web sessions directly so any nearby browser can send or receive',
      'Optional per-user Windows startup toggle and active-transfer exit confirmation guard',
    ],
  },
  {
    id: 'browser',
    name: 'Browser (SimpleShare Web)',
    subtitle: 'Mac, iPhone, iPad, Chrome & Edge on your local network',
    version: 'Built into host app (v1.0)',
    requirements: 'Safari (macOS, iPhone, iPad), Chrome, or Microsoft Edge on the same Wi-Fi, hotspot, or LAN',
    description:
      'Use SimpleShare on Mac, iPhone, iPad, or any browser without installing an app. Start SimpleShare Web on Android or Windows, then open the QR code or local http://<lan-ip>:<port> link in Safari or Chrome.',
    primaryUrl: '',
    primaryLabel: 'Hosted Inside SimpleShare App',
    secondaryUrl: '',
    secondaryLabel: '',
    unavailableNote:
      'Runs locally from SimpleShare → Browser Sharing on your Android or Windows device—no Mac/iOS App Store install needed.',
    releaseNotes: [
      'Works on macOS Safari/Chrome and iPhone/iPad Safari with zero app installation',
      'Single-use QR bootstrap token + 6-digit manual access code fallback',
      'iOS Photo Library + Files picker, RFC 5987 filenames, and streaming downloads',
    ],
  },
];

export const faqs: FaqItem[] = [
  {
    question: 'What is SimpleShare?',
    answer:
      'SimpleShare is an offline peer-to-peer local file-sharing application for Android, Windows, and local web browsers (SimpleShare Web). It transfers files, folders, and short text snippets directly across devices on the same network.',
  },
  {
    question: 'Does SimpleShare require internet?',
    answer:
      'No. File transfers, device discovery, QR pairing, and SimpleShare Web run over your local Wi-Fi, mobile hotspot, or USB tethering network without cloud storage, user accounts, or external signaling servers.',
  },
  {
    question: 'Can I transfer files between Android and Windows?',
    answer:
      'Yes. SimpleShare is built specifically for Android ↔ Windows, Android ↔ Android, Windows ↔ Windows, and Browser ↔ Android/Windows transfers over a reachable local subnet. Native cross-device runs await final signed device testing.',
  },
  {
    question: 'Does it support large files?',
    answer:
      'Yes. Files stream over local HTTP with 512 KiB chunked reads/writes, backpressure streaming, SHA-256 checksum verification, .simpleshare.part staging, and byte-offset resume recovery instead of loading whole files into RAM.',
  },
  {
    question: 'Can I transfer entire folders?',
    answer:
      'Yes. SimpleShare preserves nested folder hierarchy and empty directories across native Android/Windows transfers as well as drag-and-drop or folder-picker uploads in compatible browsers.',
  },
  {
    question: 'Is an account required?',
    answer:
      'No. SimpleShare has no accounts, sign-ups, profiles, telemetry, or cloud sync.',
  },
  {
    question: 'Where are received files saved?',
    answer:
      'On Windows, files save to your chosen destination folder (defaulting inside Downloads/SimpleShare). On Android, files automatically save to Downloads/SimpleShare by default—or you can pick any custom folder via the system Storage Access Framework picker. File conflict rules default to safe renaming (rename, skip, or explicit replace).',
  },
  {
    question: 'Can I use SimpleShare on Mac, iPhone, or iPad?',
    answer:
      'Yes—without installing any Apple app. Connect your Mac, iPhone, or iPad to the same Wi-Fi or mobile hotspot as your Android or Windows SimpleShare device, open SimpleShare Web (which displays your exact http://<ip>:<port> URL, QR code, and 6-digit pairing code—also shown on the Home card and Receive screen), and open that link in Safari or Chrome.',
  },
  {
    question: 'Can I transfer files from Mac to Mac?',
    answer:
      'Because macOS uses SimpleShare Web in the browser (without a native Mac host app), browsers cannot host a local server on their own. To move files between two Macs with SimpleShare, connect both Macs to an Android or Windows SimpleShare host on the same Wi-Fi/hotspot: Mac 1 uploads to the host via SimpleShare Web, and the host sends to Mac 2 offline. For direct Mac-to-Mac transfers without a host, use AirDrop.',
  },
  {
    question: 'Is browser sharing supported?',
    answer:
      'Yes. Start Browser Sharing inside SimpleShare on Android or Windows to generate a local LAN URL and QR code. Another device can open that local address in Safari (macOS/iOS/iPadOS), Chrome, or Edge to send or receive files without installing an app.',
  },
  {
    question: 'Why can’t my devices find each other?',
    answer:
      'Common causes include Guest/Public Wi-Fi AP Isolation (which blocks device-to-device traffic), an active VPN tunnel, Windows Defender Firewall set to Public instead of Private network, or routers dropping UDP multicast. Use SimpleShare’s built-in Troubleshooting sheet, switch to a Private Wi-Fi/hotspot, or connect via QR code / manual IP.',
  },
  {
    question: 'Does it work on mobile hotspots?',
    answer:
      'Yes. When multicast is filtered by a hotspot or router, SimpleShare supplements UDP multicast and broadcast with direct HTTP peer registration and gateway (.1) endpoint probing plus manual QR/IP pairing.',
  },
  {
    question: 'Is SimpleShare free?',
    answer:
      'SimpleShare is built with zero ads, subscriptions, or paywalls.',
  },
];

export const showcaseScreens: ShowcaseScreen[] = [
  {
    id: 'home',
    label: 'Home & Quick Actions',
    platformTag: 'Windows & Android',
    summary: 'At-a-glance device identity, local network reachability status, and direct Send / Receive / Browser Sharing entry points.',
    details: [
      'Displays active local IPv4 address, HTTP listener port, and saved storage destination',
      'Clean NavigationRail on desktop and bottom NavigationBar on mobile viewports',
      'Zero accounts or background cloud sync indicators',
    ],
  },
  {
    id: 'nearby',
    label: 'Nearby Devices & QR Pairing',
    platformTag: 'Discovery Engine',
    summary: 'Automatic local peer list combining UDP multicast, broadcast, and HTTP peer registration with one-tap Favorites.',
    details: [
      'Displays device platform, alias, favorite star, and discovery method',
      'Includes QR pairing scanner/generator and Manual IP + port dialog',
      'Built-in Network Troubleshooting guide for AP isolation and Windows Firewall',
    ],
  },
  {
    id: 'send',
    label: 'Send Files, Folders & Text',
    platformTag: 'Files + Clipboard',
    summary: 'Queue individual files, entire nested folders, drag-and-drop items, or offline text/URL snippets with explicit consent.',
    details: [
      'Preserves relative directory structure and empty folder markers',
      'Explicit on-tap "Paste Clipboard" action — no background clipboard snooping',
      'Choose any nearby peer or connected SimpleShare Web browser client',
    ],
  },
  {
    id: 'approval',
    label: 'Incoming Transfer & Conflicts',
    platformTag: 'Consent Gate',
    summary: 'Receivers always review sender identity, file count, total size, and conflict policy before any byte is written.',
    details: [
      'Per-offer file conflict policy selector: Rename (default), Skip, or Replace',
      'Scoped bearer upload tokens are minted only after explicit receiver approval',
      'Optional per-device fast-accept stays disabled by default until manually opted in',
    ],
  },
  {
    id: 'progress',
    label: 'Progress & Completion',
    platformTag: 'High-Speed Pipeline',
    summary: 'Live throttled transfer speed (decimal MB/s), calculated ETA, pause/resume/cancel controls, and SHA-256 verification status.',
    details: [
      'Streams chunks with bounded memory and keeps device awake during active transfers',
      'Atomic promotion from .simpleshare.part only after matching SHA-256 digest',
      'Clean completion card with one-tap open folder / share again actions',
    ],
  },
  {
    id: 'web',
    label: 'SimpleShare Web (Browser)',
    platformTag: 'Chrome & Edge LAN UI',
    summary: 'Host-served web interface inside SimpleShare native apps so any nearby browser can send or download files over LAN.',
    details: [
      'Single-use QR bootstrap token scrubbed from browser URL history + 6-digit fallback code',
      'Strict Host, Origin, and X-SimpleShare-CSRF validation with max 5 clients',
      'Note: Native Android & Windows store screenshots will be added after signed release builds run on target devices.',
    ],
  },
];
