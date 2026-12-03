import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_spacing.dart';
import 'package:simpleshare/features/connections/domain/connection_record.dart';
import 'package:simpleshare/features/connections/presentation/connection_provider.dart';
import 'package:simpleshare/features/devices/presentation/device_details_screen.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';
import 'package:simpleshare/shared/models/discovered_device.dart';
import 'package:simpleshare/shared/widgets/app_surface.dart';
import 'package:simpleshare/shared/widgets/connection_status_badge.dart';
import 'package:simpleshare/shared/widgets/section_header.dart';

class ConnectedDevicesScreen extends ConsumerWidget {
  const ConnectedDevicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connectionAsync = ref.watch(connectionStateProvider);

    return AppPageScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(
            title: 'Paired Devices',
            subtitle: 'Manage active connections and saved local peers.',
          ),
          const SizedBox(height: AppSpacing.md),
          connectionAsync.when(
            loading: () => const AppSurface(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            error: (error, _) => AppSurface(
              padding: const EdgeInsets.all(14),
              child: Text('Error loading paired devices: $error'),
            ),
            data: (state) {
              final pairedPeers = state.peers
                  .where((peer) => peer.isPaired)
                  .toList(growable: false);

              if (pairedPeers.isEmpty) {
                return const AppEmptyState(
                  icon: Icons.link_off_rounded,
                  title: 'No paired devices yet',
                  subtitle:
                      'Connect from Nearby Devices, scan a QR code, or enter a local IP address.',
                );
              }

              return AppSurface(
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: pairedPeers.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (context, index) =>
                      _PairedPeerRow(peer: pairedPeers[index]),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PairedPeerRow extends ConsumerWidget {
  const _PairedPeerRow({required this.peer});

  final PeerConnectionRecord peer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final manager = ref.read(connectionManagerProvider);
    final isConnected = peer.status == ConnectionStatus.connected;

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
      subtitle: Text(
        '${peer.platform.displayName} • ${peer.endpointLabel} • ${_formatLastConnected(peer.lastConnectedAt)}',
        style: textTheme.bodySmall,
      ),
      trailing: Wrap(
        spacing: 6,
        children: [
          if (isConnected)
            OutlinedButton(
              onPressed: () => manager.disconnectDevice(peer.deviceId),
              child: const Text('Disconnect'),
            )
          else
            FilledButton(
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
              child: const Text('Connect'),
            ),
          IconButton(
            tooltip: 'Forget device',
            visualDensity: VisualDensity.compact,
            onPressed: () => _confirmForget(context, manager),
            icon: const Icon(Icons.delete_outline_rounded, size: 19),
          ),
        ],
      ),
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
    );
  }

  Future<void> _confirmForget(BuildContext context, dynamic manager) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Forget Device'),
        content: Text('Remove ${peer.displayLabel} from saved paired devices?'),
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
    String twoDigits(int v) => v.toString().padLeft(2, '0');
    return '${local.year}-${twoDigits(local.month)}-${twoDigits(local.day)} ${twoDigits(local.hour)}:${twoDigits(local.minute)}';
  }
}
