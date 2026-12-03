import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/features/connections/domain/connection_record.dart';
import 'package:simpleshare/features/connections/presentation/connection_provider.dart';
import 'package:simpleshare/features/connections/presentation/manual_connection_screen.dart';
import 'package:simpleshare/features/devices/presentation/device_details_screen.dart';
import 'package:simpleshare/features/discovery/presentation/discovery_troubleshooting_sheet.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/features/pairing/presentation/qr_pairing_screen.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';
import 'package:simpleshare/shared/models/discovered_device.dart';
import 'package:simpleshare/shared/widgets/connection_status_badge.dart';
import 'package:simpleshare/shared/widgets/section_header.dart';

class NearbyDevicesScreen extends ConsumerWidget {
  const NearbyDevicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(localSessionProvider);
    final connectionAsync = ref.watch(connectionStateProvider);
    final textTheme = Theme.of(context).textTheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 780;
        final horizontalPadding = isWide ? 32.0 : 18.0;

        return RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () => ref
              .read(localSessionProvider.notifier)
              .refreshNetworkAndAnnounce(),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: 24,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHeader(
                      title: 'Nearby Devices',
                      subtitle: session.isDiscoveryRunning
                          ? 'Scanning your local network for SimpleShare peers'
                          : 'Discovery paused',
                      trailing: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          IconButton(
                            tooltip: 'Discovery Troubleshooting',
                            onPressed: () =>
                                showDiscoveryTroubleshootingDialog(context),
                            icon: const Icon(Icons.help_outline_rounded),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const ManualConnectionScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.dialpad_rounded, size: 17),
                            label: const Text('Manual IP'),
                          ),
                          FilledButton.icon(
                            onPressed: () => ref
                                .read(localSessionProvider.notifier)
                                .refreshNetworkAndAnnounce(),
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Rescan'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _ScanningBanner(session: session),
                    const SizedBox(height: 18),
                    if (session.errorMessage != null &&
                        !session.isDiscoveryRunning)
                      _NetworkErrorCard(
                        message: session.errorMessage!,
                        onRetry: () =>
                            ref.read(localSessionProvider.notifier).startAll(),
                      )
                    else
                      connectionAsync.when(
                        loading: () => const Card(
                          child: Padding(
                            padding: EdgeInsets.all(32),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        ),
                        error: (error, _) => _NetworkErrorCard(
                          message: 'Unable to watch discovery state: $error',
                          onRetry: () => ref
                              .read(localSessionProvider.notifier)
                              .refreshNetworkAndAnnounce(),
                        ),
                        data: (state) {
                          final nearby = state.nearbyPeers;
                          if (nearby.isEmpty) {
                            return _EmptyNearbyCard(
                              hasInterfaces: session.interfaces.isNotEmpty,
                              onOpenQr: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => Scaffold(
                                      appBar: AppBar(
                                        title: const Text('QR Pairing'),
                                      ),
                                      body: const QrPairingScreen(),
                                    ),
                                  ),
                                );
                              },
                              onOpenManual: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const ManualConnectionScreen(),
                                  ),
                                );
                              },
                            );
                          }

                          return Column(
                            children: [
                              for (final peer in nearby) ...[
                                _NearbyPeerRow(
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
                                ),
                                const SizedBox(height: 10),
                              ],
                              const SizedBox(height: 8),
                              Text(
                                'Devices are removed automatically if they stop responding for 15 seconds.',
                                style: textTheme.bodySmall,
                                textAlign: TextAlign.center,
                              ),
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ScanningBanner extends StatelessWidget {
  const _ScanningBanner({required this.session});

  final LocalSessionState session;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final primary = session.primaryInterface;

    return Card(
      color: AppColors.softMint,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            if (session.isDiscoveryRunning)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: AppColors.primary,
                ),
              )
            else
              const Icon(
                Icons.wifi_off_rounded,
                size: 20,
                color: AppColors.warning,
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                primary != null
                    ? 'Active interface: ${primary.name} (${primary.address})'
                    : 'No active local IPv4 interface detected. Connect to Wi-Fi, hotspot, or USB tethering.',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.deepForest,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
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

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.softMint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(peer.platform.icon, color: AppColors.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            peer.deviceName,
                            style: textTheme.titleSmall,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 10),
                        ConnectionStatusBadge(status: peer.status),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${peer.platform.displayName} • ${peer.endpointLabel}',
                      style: textTheme.bodySmall,
                    ),
                    if (peer.lastError != null &&
                        peer.status == ConnectionStatus.failed) ...[
                      const SizedBox(height: 4),
                      Text(
                        peer.lastError!,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (peer.status == ConnectionStatus.connected)
                OutlinedButton(onPressed: onTap, child: const Text('Details'))
              else if (isBusy)
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                )
              else
                FilledButton(
                  onPressed: onConnect,
                  child: const Text('Connect'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyNearbyCard extends StatelessWidget {
  const _EmptyNearbyCard({
    required this.hasInterfaces,
    required this.onOpenQr,
    required this.onOpenManual,
  });

  final bool hasInterfaces;
  final VoidCallback onOpenQr;
  final VoidCallback onOpenManual;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
        child: Column(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: AppColors.softMint,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.radar_rounded,
                color: AppColors.primary,
                size: 28,
              ),
            ),
            const SizedBox(height: 16),
            Text('No nearby devices found', style: textTheme.titleMedium),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Text(
                hasInterfaces
                    ? 'Make sure SimpleShare is open on your other Android or Windows device on the same Wi-Fi or hotspot. If your router blocks multicast, pair using a QR code or manual IP.'
                    : 'No local network connection is active right now. Connect to Wi-Fi, mobile hotspot, or USB tethering and tap Rescan.',
                style: textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: onOpenQr,
                  icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                  label: const Text('Pair with QR'),
                ),
                OutlinedButton.icon(
                  onPressed: onOpenManual,
                  icon: const Icon(Icons.dialpad_rounded, size: 18),
                  label: const Text('Manual IP'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NetworkErrorCard extends StatelessWidget {
  const _NetworkErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: AppColors.error,
              size: 36,
            ),
            const SizedBox(height: 12),
            Text('Discovery unavailable', style: textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              message,
              style: textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
