import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/features/connections/domain/connection_record.dart';
import 'package:simpleshare/features/connections/presentation/connection_provider.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';
import 'package:simpleshare/shared/models/discovered_device.dart';
import 'package:simpleshare/shared/utils/formatters.dart';
import 'package:simpleshare/shared/widgets/connection_status_badge.dart';

class DeviceDetailsScreen extends ConsumerWidget {
  const DeviceDetailsScreen({
    super.key,
    required this.deviceId,
    this.initialRecord,
  });

  final String deviceId;
  final PeerConnectionRecord? initialRecord;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connectionState = ref.watch(connectionStateProvider).asData?.value;
    final peer = connectionState?.findById(deviceId) ?? initialRecord;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Device Details'),
        actions: [
          if (peer != null)
            IconButton(
              tooltip: peer.isFavorite
                  ? 'Remove from Favorites'
                  : 'Add to Favorites',
              onPressed: () => ref
                  .read(connectionManagerProvider)
                  .toggleFavorite(peer.deviceId),
              icon: Icon(
                peer.isFavorite
                    ? Icons.star_rounded
                    : Icons.star_outline_rounded,
                color: peer.isFavorite ? AppColors.warning : null,
              ),
            ),
        ],
      ),
      body: peer == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.devices_other_rounded,
                      size: 40,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Device is no longer available',
                      style: textTheme.titleMedium,
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Go Back'),
                    ),
                  ],
                ),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 52,
                                    height: 52,
                                    decoration: BoxDecoration(
                                      color: AppColors.softMint,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Icon(
                                      peer.platform.icon,
                                      color: AppColors.primary,
                                      size: 26,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          peer.displayLabel,
                                          style: textTheme.titleLarge,
                                        ),
                                        if (peer.alias != null)
                                          Text(
                                            'Original name: ${peer.deviceName}',
                                            style: textTheme.bodySmall,
                                          ),
                                        const SizedBox(height: 4),
                                        Text(
                                          peer.platform.displayName,
                                          style: textTheme.bodyMedium,
                                        ),
                                      ],
                                    ),
                                  ),
                                  ConnectionStatusBadge(status: peer.status),
                                ],
                              ),
                              const SizedBox(height: 20),
                              const Divider(),
                              const SizedBox(height: 16),
                              _DetailRow(
                                label: 'Connection Method',
                                value: peer.connectionMethod.label,
                              ),
                              const SizedBox(height: 10),
                              _DetailRow(
                                label: 'Local Endpoint',
                                value: peer.endpointLabel,
                              ),
                              const SizedBox(height: 10),
                              _DetailRow(
                                label: 'Device ID',
                                value: peer.deviceId,
                              ),
                              if (peer.lastConnectedAt != null) ...[
                                const SizedBox(height: 10),
                                _DetailRow(
                                  label: 'Last Connected',
                                  value: Formatters.formatTimestamp(
                                    peer.lastConnectedAt!,
                                  ),
                                ),
                              ],
                              if (peer.lastSeenAt != null) ...[
                                const SizedBox(height: 10),
                                _DetailRow(
                                  label: 'Last Seen',
                                  value: Formatters.formatTimestamp(
                                    peer.lastSeenAt!,
                                  ),
                                ),
                              ],
                              if (peer.isPaired) ...[
                                const SizedBox(height: 12),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: OutlinedButton.icon(
                                    onPressed: () => _showRenameAliasDialog(
                                      context,
                                      ref,
                                      peer,
                                    ),
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 16,
                                    ),
                                    label: const Text('Edit Local Alias'),
                                  ),
                                ),
                              ],
                              if (peer.lastError != null) ...[
                                const SizedBox(height: 14),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppColors.errorSoft,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    peer.lastError!,
                                    style: textTheme.bodySmall?.copyWith(
                                      color: AppColors.error,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 18),
                              Text('Capabilities', style: textTheme.titleSmall),
                              const SizedBox(height: 10),
                              if (peer.capabilities.isEmpty)
                                Text(
                                  'No capabilities advertised yet.',
                                  style: textTheme.bodySmall,
                                )
                              else
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final cap in peer.capabilities)
                                      Chip(label: Text(cap)),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (peer.isPaired) ...[
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Trusted Device Controls',
                                  style: textTheme.titleSmall,
                                ),
                                const SizedBox(height: 6),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text(
                                    'Require confirmation on incoming files',
                                  ),
                                  subtitle: const Text(
                                    'Recommended: always ask before saving incoming transfers.',
                                  ),
                                  value: peer.requireConfirmation,
                                  onChanged: (val) => ref
                                      .read(connectionManagerProvider)
                                      .setTrustSettings(
                                        peer.deviceId,
                                        requireConfirmation: val,
                                        fastAcceptEnabled: val
                                            ? false
                                            : peer.fastAcceptEnabled,
                                      ),
                                ),
                                if (!peer.requireConfirmation)
                                  SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: const Text(
                                      'Enable Fast-Accept (Opt-In)',
                                    ),
                                    subtitle: const Text(
                                      'Auto-accepts only when destination folder is valid and no filename conflicts exist.',
                                    ),
                                    value: peer.fastAcceptEnabled,
                                    onChanged: (val) => ref
                                        .read(connectionManagerProvider)
                                        .setTrustSettings(
                                          peer.deviceId,
                                          fastAcceptEnabled: val,
                                        ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      _ConnectionActions(peer: peer),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _ConnectionActions extends ConsumerWidget {
  const _ConnectionActions({required this.peer});

  final PeerConnectionRecord peer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final manager = ref.read(connectionManagerProvider);

    if (peer.status == ConnectionStatus.connecting ||
        peer.status == ConnectionStatus.awaitingApproval) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  peer.status == ConnectionStatus.awaitingApproval
                      ? 'Waiting for ${peer.deviceName} to accept the connection...'
                      : 'Connecting to ${peer.deviceName}...',
                ),
              ),
              TextButton(
                onPressed: manager.cancelActiveAttempt,
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      );
    }

    if (peer.status == ConnectionStatus.connected) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => manager.disconnectDevice(peer.deviceId),
              icon: const Icon(Icons.link_off_rounded, size: 18),
              label: const Text('Disconnect'),
            ),
          ),
          if (peer.isPaired) ...[
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: () async {
                await manager.forgetDevice(peer.deviceId);
                if (context.mounted) Navigator.of(context).pop();
              },
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: const Text('Forget'),
            ),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
          icon: const Icon(Icons.link_rounded, size: 18),
          label: Text(
            peer.isPaired ? 'Reconnect Device' : 'Request Connection',
          ),
        ),
        if (peer.isPaired) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () async {
              await manager.forgetDevice(peer.deviceId);
              if (context.mounted) Navigator.of(context).pop();
            },
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Forget Paired Device'),
          ),
        ],
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Text(label, style: textTheme.bodyMedium),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

Future<void> _showRenameAliasDialog(
  BuildContext context,
  WidgetRef ref,
  PeerConnectionRecord peer,
) async {
  final controller = TextEditingController(text: peer.alias ?? peer.deviceName);
  final result = await showDialog<String?>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Local Device Alias'),
      content: TextField(
        controller: controller,
        maxLength: 40,
        decoration: const InputDecoration(
          labelText: 'Custom nickname (stored only on this device)',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(''),
          child: const Text('Reset'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(ctx).pop(null),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (result != null) {
    await ref
        .read(connectionManagerProvider)
        .setDeviceAlias(peer.deviceId, result);
  }
}
