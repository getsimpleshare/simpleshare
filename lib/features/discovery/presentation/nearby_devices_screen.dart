import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/app/theme/app_spacing.dart';
import 'package:simpleshare/features/connections/domain/connection_record.dart';
import 'package:simpleshare/features/connections/presentation/connection_provider.dart';
import 'package:simpleshare/features/connections/presentation/manual_connection_screen.dart';
import 'package:simpleshare/features/devices/presentation/device_details_screen.dart';
import 'package:simpleshare/features/discovery/presentation/discovery_troubleshooting_sheet.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/features/pairing/presentation/qr_pairing_screen.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';
import 'package:simpleshare/shared/models/discovered_device.dart';
import 'package:simpleshare/shared/widgets/app_surface.dart';
import 'package:simpleshare/shared/widgets/connection_status_badge.dart';
import 'package:simpleshare/shared/widgets/section_header.dart';

class NearbyDevicesScreen extends ConsumerWidget {
  const NearbyDevicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(localSessionProvider);
    final connectionAsync = ref.watch(connectionStateProvider);
    final textTheme = Theme.of(context).textTheme;

    return AppPageScrollView(
      onRefresh: () =>
          ref.read(localSessionProvider.notifier).refreshNetworkAndAnnounce(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Nearby Devices',
            subtitle: session.isDiscoveryRunning
                ? 'Scanning local subnet for SimpleShare peers'
                : 'Discovery paused',
            trailing: IconButton(
              tooltip: 'Discovery Troubleshooting',
              visualDensity: VisualDensity.compact,
              onPressed: () => showDiscoveryTroubleshootingDialog(context),
              icon: const Icon(Icons.help_outline_rounded, size: 19),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => ref
                    .read(localSessionProvider.notifier)
                    .refreshNetworkAndAnnounce(),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Rescan'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ManualConnectionScreen(),
                    ),
                  );
                },
                icon: const Icon(Icons.dialpad_rounded, size: 16),
                label: const Text('Manual IP'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          _ScanningStrip(session: session),
          const SizedBox(height: AppSpacing.md),
          if (session.errorMessage != null && !session.isDiscoveryRunning)
            AppEmptyState(
              icon: Icons.error_outline_rounded,
              title: 'Discovery unavailable',
              subtitle: session.errorMessage!,
              actions: [
                FilledButton(
                  onPressed: () =>
                      ref.read(localSessionProvider.notifier).startAll(),
                  child: const Text('Retry'),
                ),
              ],
            )
          else
            connectionAsync.when(
              loading: () => const AppSurface(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              ),
              error: (error, _) => AppEmptyState(
                icon: Icons.error_outline_rounded,
                title: 'Discovery error',
                subtitle: '$error',
                actions: [
                  FilledButton(
                    onPressed: () => ref
                        .read(localSessionProvider.notifier)
                        .refreshNetworkAndAnnounce(),
                    child: const Text('Retry'),
                  ),
                ],
              ),
              data: (state) {
                final nearby = state.nearbyPeers;
                if (nearby.isEmpty) {
                  return AppEmptyState(
                    icon: Icons.radar_rounded,
                    title: 'No nearby devices found',
                    subtitle: session.interfaces.isNotEmpty
                        ? 'Keep SimpleShare open on another device on the same Wi-Fi or hotspot, or pair via QR / Manual IP.'
                        : 'No active local IPv4 network detected. Connect to Wi-Fi, hotspot, or USB tethering.',
                    actions: [
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => Scaffold(
                                appBar: AppBar(title: const Text('QR Pairing')),
                                body: const QrPairingScreen(),
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                        label: const Text('Pair with QR'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const ManualConnectionScreen(),
                            ),
                          );
                        },
                        icon: const Icon(Icons.dialpad_rounded, size: 16),
                        label: const Text('Manual IP'),
                      ),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppSurface(
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: nearby.length,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (context, index) {
                          final peer = nearby[index];
                          return _NearbyPeerRow(
                            peer: peer,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => DeviceDetailsScreen(
                                    deviceId: peer.deviceId,
                                    initialRecord: peer,
                                  ),
                                ),
                              );
                            },
                            onConnect: () {
                              ref
                                  .read(connectionManagerProvider)
                                  .connectToDiscoveredDevice(
                                    DiscoveredDevice(
                                      deviceId: peer.deviceId,
                                      deviceName: peer.deviceName,
                                      platform: peer.platform,
                                      protocolVersion: 1,
                                      ipAddress: peer.ipAddress,
                                      httpPort: peer.httpPort,
                                      capabilities: peer.capabilities,
                                      lastSeen: DateTime.now(),
                                    ),
                                  );
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Peers expire if unreachable for 15 seconds.',
                      style: textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _ScanningStrip extends StatelessWidget {
  const _ScanningStrip({required this.session});

  final LocalSessionState session;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final primary = session.primaryInterface;

    return AppSurface(
      color: palette.softMint,
      borderColor: palette.borderStrong,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          if (session.isDiscoveryRunning && primary != null)
            SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: palette.primary,
              ),
            )
          else
            Icon(
              primary != null ? Icons.lan_outlined : Icons.wifi_off_rounded,
              size: 17,
              color: primary != null ? palette.primary : palette.warning,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              primary != null
                  ? 'Active interface: ${primary.name} (${primary.address})'
                  : 'No active local IPv4 interface detected.',
              style: textTheme.bodySmall?.copyWith(
                color: palette.deepForest,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NearbyPeerRow extends StatelessWidget {
  const _NearbyPeerRow({
    required this.peer,
    required this.onTap,
    required this.onConnect,
  });

  final PeerConnectionRecord peer;
  final VoidCallback onTap;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isBusy =
        peer.status == ConnectionStatus.connecting ||
        peer.status == ConnectionStatus.awaitingApproval;

    return ListTile(
      leading: AppIconBadge(icon: peer.platform.icon, size: 36, iconSize: 18),
      title: Row(
        children: [
          Flexible(
            child: Text(
              peer.displayLabel,
              style: textTheme.titleSmall,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          ConnectionStatusBadge(status: peer.status),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${peer.platform.displayName} • ${peer.endpointLabel}',
            style: textTheme.bodySmall,
          ),
          if (peer.lastError != null && peer.status == ConnectionStatus.failed)
            Text(
              peer.lastError!,
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.of(context).error,
              ),
            ),
        ],
      ),
      trailing: peer.status == ConnectionStatus.connected
          ? OutlinedButton(onPressed: onTap, child: const Text('Details'))
          : isBusy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : FilledButton(onPressed: onConnect, child: const Text('Connect')),
      onTap: onTap,
    );
  }
}
