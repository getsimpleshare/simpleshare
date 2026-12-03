import 'package:flutter/material.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/l10n/app_localizations.dart';

/// User-friendly offline network discovery troubleshooting sheet / dialog.
Future<void> showDiscoveryTroubleshootingDialog(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  final items = <(IconData, String, String)>[
    (
      Icons.wifi_rounded,
      l10n.isHindi ? 'एक ही लोकल नेटवर्क चुनें' : 'Use the Same Local Network',
      l10n.isHindi
          ? 'सुनिश्चित करें कि दोनों डिवाइस एक ही Wi-Fi, मोबाइल हॉटस्पॉट या USB टेथरिंग नेटवर्क से जुड़े हैं।'
          : 'Make sure both devices are on the same reachable Wi-Fi network, mobile hotspot, or USB tethering connection.',
    ),
    (
      Icons.public_off_rounded,
      l10n.isHindi ? 'गेस्ट Wi-Fi आइसोलेशन' : 'Guest Network Isolation',
      l10n.isHindi
          ? 'पब्लिक या गेस्ट Wi-Fi अक्सर डिवाइस के बीच सीधे संपर्क (AP Isolation) को ब्लॉक करते हैं। मानक निजी Wi-Fi या हॉटस्पॉट आज़माएँ।'
          : 'Hotel, office, and guest Wi-Fi networks often enable client/AP isolation that blocks peer-to-peer traffic.',
    ),
    (
      Icons.vpn_lock_rounded,
      l10n.isHindi ? 'VPN और कस्टम फ़ायरवॉल' : 'VPN Interference',
      l10n.isHindi
          ? 'सक्रिय VPN लोकल नेटवर्क ट्रैफ़िक को मोड़ सकते हैं। यदि डिवाइस नहीं दिखते, तो अस्थायी रूप से VPN बंद करें या LAN बायपास चालू करें।'
          : 'Active VPN clients can route local traffic away from your LAN. Allow LAN access in your VPN or pause the VPN briefly.',
    ),
    (
      Icons.security_rounded,
      l10n.isHindi
          ? 'Windows फ़ायरवॉल अनुमति'
          : 'Windows Firewall Private Profile',
      l10n.isHindi
          ? 'Windows पर सुनिश्चित करें कि आपका Wi-Fi "Private network" के रूप में सेट है और Windows Defender Firewall में SimpleShare को अनुमति है।'
          : 'On Windows, set your Wi-Fi/Ethernet profile to Private and allow SimpleShare through Windows Defender Firewall.',
    ),
    (
      Icons.qr_code_2_rounded,
      l10n.isHindi
          ? 'हॉटस्पॉट / मैनुअल विकल्प'
          : 'Mobile Hotspot Isolation Fallback',
      l10n.isHindi
          ? 'कुछ मोबाइल हॉटस्पॉट मल्टीकास्ट ब्लॉक करते हैं। ऐसे में Manual IP, QR Pairing, या SimpleShare Web का उपयोग करें।'
          : 'Some mobile hotspots block UDP multicast or client-to-client routing. Use Manual IP, QR Pairing, or SimpleShare Web.',
    ),
  ];

  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.troubleshootingTitle),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final item in items) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppColors.of(ctx).softMint,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        item.$1,
                        size: 18,
                        color: AppColors.of(ctx).primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.$2,
                            style: Theme.of(ctx).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.$3,
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(l10n.isHindi ? 'ठीक है' : 'Got It'),
        ),
      ],
    ),
  );
}
