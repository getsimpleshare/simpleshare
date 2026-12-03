import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/features/connections/domain/connection_record.dart';
import 'package:simpleshare/features/connections/presentation/connection_provider.dart';
import 'package:simpleshare/features/devices/presentation/device_details_screen.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';
import 'package:simpleshare/shared/models/discovered_device.dart';
import 'package:simpleshare/shared/widgets/connection_status_badge.dart';
import 'package:simpleshare/shared/widgets/section_header.dart';

class ConnectedDevicesScreen extends ConsumerWidget {
  const ConnectedDevicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connectionAsync = ref.watch(connectionStateProvider);
    final textTheme = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionHeader(
                title: 'Connected & Paired Devices',
                subtitle:
                    'Manage active connections and previously paired peers.',
              ),
              const SizedBox(height: 18),
              connectionAsync.when(
                loading: () => const Card(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
                error: (error, _) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('Error loading paired devices: $error'),
                  ),
                ),
                data: (state) {
                  final pairedPeers = state.peers
                      .where((peer) => peer.isPaired)
                      .toList(growable: false);

                  if (pairedPeers.isEmpty) {
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 36,
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: AppColors.softMint,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.link_off_rounded,
                                color: AppColors.primary,
                                size: 26,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'No paired devices yet',
                              style: textTheme.titleMedium,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Connect from Nearby Devices, scan a pairing QR code, or enter a local IP address.',
                              style: textTheme.bodyMedium,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: [
                      for (final peer in pairedPeers) ...[
                        _PairedPeerCard(peer: peer),
                        const SizedBox(height: 12),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PairedPeerCard extends ConsumerWidget {
  const _PairedPeerCard({required this.peer});

  final PeerConnectionRecord peer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final manager = ref.read(connectionManagerProvider);
    final isConnected = peer.status == ConnectionStatus.connected;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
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
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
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
                          '${peer.platform.displayName} • ${peer.endpointLabel} • ${_formatLastConnected(peer.lastConnectedAt)}',
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (isConnected)
                    OutlinedButton.icon(
                      onPressed: () => manager.disconnectDevice(peer.deviceId),
                      icon: const Icon(Icons.link_off_rounded, size: 17),
                      label: const Text('Disconnect'),
                    )
                  else
                    FilledButton.icon(
                      onPressed: () {
                        manager.connectToDiscoveredDevice(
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
                      icon: const Icon(Icons.link_rounded, size: 17),
                      label: const Text('Connect'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _confirmForget(context, manager),
                    icon: const Icon(Icons.delete_outline_rounded, size: 17),
                    label: const Text('Forget'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmForget(BuildContext context, dynamic manager) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Forget Device'),
        content: Text('Remove ${peer.deviceName} from saved paired devices?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Forget'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await manager.forgetDevice(peer.deviceId);
    }
  }

  String _formatLastConnected(DateTime? timestamp) {
    if (timestamp == null) return 'Never connected';
    final local = timestamp.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return 'Last connected ${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} $hh:$mm';
  }
}
