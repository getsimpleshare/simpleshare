import 'package:flutter/material.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/app/theme/app_spacing.dart';
import 'package:simpleshare/features/browser_sharing/presentation/browser_sharing_screen.dart';
import 'package:simpleshare/features/connections/presentation/connected_devices_screen.dart';
import 'package:simpleshare/features/discovery/presentation/nearby_devices_screen.dart';
import 'package:simpleshare/features/pairing/presentation/qr_pairing_screen.dart';

enum _DevicesSection { nearby, connected, qrPair, webShare }

/// Unified Devices hub providing Nearby Discovery, Paired devices,
/// QR Pairing, and Browser Sharing.
class DevicesHubScreen extends StatefulWidget {
  const DevicesHubScreen({super.key});

  @override
  State<DevicesHubScreen> createState() => _DevicesHubScreenState();
}

class _DevicesHubScreenState extends State<DevicesHubScreen> {
  _DevicesSection _section = _DevicesSection.nearby;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Column(
      children: [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: palette.surface,
            border: Border(bottom: BorderSide(color: palette.border)),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: Center(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<_DevicesSection>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: _DevicesSection.nearby,
                    label: Text('Nearby'),
                    icon: Icon(Icons.radar_rounded, size: 16),
                  ),
                  ButtonSegment(
                    value: _DevicesSection.connected,
                    label: Text('Paired'),
                    icon: Icon(Icons.link_rounded, size: 16),
                  ),
                  ButtonSegment(
                    value: _DevicesSection.qrPair,
                    label: Text('QR Pair'),
                    icon: Icon(Icons.qr_code_2_rounded, size: 16),
                  ),
                  ButtonSegment(
                    value: _DevicesSection.webShare,
                    label: Text('Web Share'),
                    icon: Icon(Icons.language_rounded, size: 16),
                  ),
                ],
                selected: <_DevicesSection>{_section},
                onSelectionChanged: (values) {
                  setState(() => _section = values.first);
                },
              ),
            ),
          ),
        ),
        Expanded(
          child: switch (_section) {
            _DevicesSection.nearby => const NearbyDevicesScreen(),
            _DevicesSection.connected => const ConnectedDevicesScreen(),
            _DevicesSection.qrPair => const QrPairingScreen(),
            _DevicesSection.webShare => const BrowserSharingScreen(),
          },
        ),
      ],
    );
  }
}
