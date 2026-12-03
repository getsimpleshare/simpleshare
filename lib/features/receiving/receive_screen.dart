import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/transfer/transfer_progress.dart';
import 'package:simpleshare/features/devices/device_identity_provider.dart';
import 'package:simpleshare/features/transfers/presentation/active_transfer_screen.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';
import 'package:simpleshare/shared/utils/formatters.dart';
import 'package:simpleshare/shared/widgets/section_header.dart';
import 'package:simpleshare/shared/widgets/status_pill.dart';

class ReceiveScreen extends ConsumerWidget {
  const ReceiveScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(localSessionProvider);
    final identity = ref.watch(deviceIdentityProvider).asData?.value;
    final transferState = ref.watch(transferManagerStateProvider).asData?.value;
    final destInfoAsync = ref.watch(destinationInfoProvider);
    final textTheme = Theme.of(context).textTheme;

    final receivingEnabled = transferState?.receivingEnabled ?? true;
    final activeIncoming =
        (transferState?.sessions ?? const <TransferSessionState>[])
            .where(
              (s) =>
                  s.direction == TransferDirection.incoming &&
                  (s.status == TransferSessionStatus.transferring ||
                      s.status == TransferSessionStatus.awaitingApproval),
            )
            .toList(growable: false);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: 'Receive Files',
                subtitle:
                    'Keep this screen or SimpleShare open to receive transfers.',
                trailing: StatusPill(
                  label: !receivingEnabled
                      ? 'Receiving Paused'
                      : session.isHttpRunning
                      ? 'Ready to Receive'
                      : 'Server Offline',
                  tone: !receivingEnabled
                      ? StatusTone.warning
                      : session.isHttpRunning
                      ? StatusTone.active
                      : StatusTone.error,
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Accept incoming transfers',
                          style: textTheme.titleSmall,
                        ),
                        subtitle: Text(
                          receivingEnabled
                              ? 'This device (${identity?.deviceName ?? "SimpleShare"}) is discoverable and ready for transfer offers.'
                              : 'Incoming file offers are temporarily paused.',
                          style: textTheme.bodySmall,
                        ),
                        activeThumbColor: AppColors.primary,
                        value: receivingEnabled,
                        onChanged: (value) {
                          ref
                              .read(transferManagerProvider)
                              .setReceivingEnabled(value);
                        },
                      ),
                      const Divider(),
                      const SizedBox(height: 14),
                      destInfoAsync.when(
                        loading: () => const LinearProgressIndicator(),
                        error: (error, _) =>
                            Text('Destination check error: $error'),
                        data: (dest) => Row(
                          children: [
                            Icon(
                              dest.isValid
                                  ? Icons.folder_outlined
                                  : Icons.folder_off_outlined,
                              color: dest.isValid
                                  ? AppColors.primary
                                  : AppColors.warning,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Save Received Files To',
                                    style: textTheme.bodySmall,
                                  ),
                                  Text(
                                    dest.label,
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton(
                              onPressed: () async {
                                await ref
                                    .read(fileSystemAdapterProvider)
                                    .pickDestinationDirectory();
                                ref.invalidate(destinationInfoProvider);
                              },
                              child: Text(
                                dest.isValid ? 'Change' : 'Choose Folder',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (activeIncoming.isNotEmpty) ...[
                Text('Active Incoming Transfers', style: textTheme.titleSmall),
                const SizedBox(height: 10),
                for (final item in activeIncoming) ...[
                  Card(
                    child: ListTile(
                      leading: const Icon(
                        Icons.downloading_rounded,
                        color: AppColors.primary,
                      ),
                      title: Text('From ${item.peerDeviceName}'),
                      subtitle: Text(
                        '${item.completedFiles}/${item.totalFiles} files • ${Formatters.formatBytes(item.bytesTransferred)} / ${Formatters.formatBytes(item.totalBytes)}',
                      ),
                      trailing: Text('${item.percentage}%'),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ActiveTransferScreen(
                              transferId: item.transferId,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 6),
              ],
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Network Reachability', style: textTheme.titleSmall),
                      const SizedBox(height: 6),
                      Text(
                        session.isHttpRunning
                            ? 'Listening on port ${session.httpPort} • UDP ${NetworkConstants.multicastGroup}:${NetworkConstants.discoveryPort}'
                            : 'Local HTTP server is offline.',
                        style: textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      if (session.interfaces.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.warningSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'No active Wi-Fi, hotspot, or USB tethering IPv4 address detected. Connect to a local network so nearby devices can reach this device.',
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                        )
                      else
                        for (final iface in session.interfaces)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Icon(
                                  iface.kind.icon,
                                  size: 18,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    '${iface.name} • http://${iface.address}:${session.httpPort ?? NetworkConstants.preferredHttpPort}',
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Copy address',
                                  onPressed: () {
                                    final url =
                                        'http://${iface.address}:${session.httpPort ?? NetworkConstants.preferredHttpPort}';
                                    Clipboard.setData(ClipboardData(text: url));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Copied $url')),
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.copy_rounded,
                                    size: 17,
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
