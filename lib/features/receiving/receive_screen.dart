import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/app/theme/app_spacing.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/transfer/transfer_progress.dart';
import 'package:simpleshare/features/devices/device_identity_provider.dart';
import 'package:simpleshare/features/transfers/presentation/active_transfer_screen.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';
import 'package:simpleshare/shared/utils/formatters.dart';
import 'package:simpleshare/shared/utils/session_status_ui.dart';
import 'package:simpleshare/shared/widgets/app_surface.dart';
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
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    final receivingEnabled = transferState?.receivingEnabled ?? true;
    final (rxLabel, rxTone) = SessionStatusUi.summarizeReceiver(
      session: session,
      receivingEnabled: receivingEnabled,
    );
    final activeIncoming =
        (transferState?.sessions ?? const <TransferSessionState>[])
            .where(
              (s) =>
                  s.direction == TransferDirection.incoming &&
                  (s.status == TransferSessionStatus.transferring ||
                      s.status == TransferSessionStatus.awaitingApproval),
            )
            .toList(growable: false);

    return AppPageScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Receive Files',
            subtitle:
                'Keep SimpleShare open so nearby senders can deliver offers.',
            trailing: StatusPill(label: rxLabel, tone: rxTone),
          ),
          const SizedBox(height: AppSpacing.md),
          AppSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  title: Text(
                    'Accept incoming transfers',
                    style: textTheme.titleSmall,
                  ),
                  subtitle: Text(
                    receivingEnabled
                        ? 'Discoverable as ${identity?.deviceName ?? "this device"} for explicit approval offers.'
                        : 'Incoming offers are currently paused.',
                    style: textTheme.bodySmall,
                  ),
                  activeThumbColor: palette.primary,
                  value: receivingEnabled,
                  onChanged: (value) {
                    ref
                        .read(transferManagerProvider)
                        .setReceivingEnabled(value);
                  },
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: destInfoAsync.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (error, _) =>
                        Text('Destination check error: $error'),
                    data: (dest) => Row(
                      children: [
                        AppIconBadge(
                          icon: dest.isValid
                              ? Icons.folder_outlined
                              : Icons.folder_off_outlined,
                          size: 36,
                          iconSize: 18,
                          backgroundColor: dest.isValid
                              ? palette.softMint
                              : palette.warningSoft,
                          iconColor: dest.isValid
                              ? palette.primary
                              : palette.warning,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Save folder', style: textTheme.bodySmall),
                              Text(
                                dest.label,
                                style: textTheme.titleSmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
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
                ),
              ],
            ),
          ),
          if (activeIncoming.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text('Active Incoming Transfers', style: textTheme.titleSmall),
            const SizedBox(height: AppSpacing.xs),
            AppSurface(
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: activeIncoming.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (context, index) {
                  final item = activeIncoming[index];
                  return ListTile(
                    leading: const AppIconBadge(
                      icon: Icons.downloading_rounded,
                      size: 36,
                      iconSize: 18,
                    ),
                    title: Text(
                      'From ${item.peerDeviceName}',
                      style: textTheme.titleSmall,
                    ),
                    subtitle: Text(
                      '${item.completedFiles}/${item.totalFiles} files • ${Formatters.formatBytes(item.bytesTransferred)} / ${Formatters.formatBytes(item.totalBytes)}',
                      style: textTheme.bodySmall,
                    ),
                    trailing: Text(
                      '${item.percentage}%',
                      style: textTheme.labelMedium?.copyWith(
                        color: palette.primary,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              ActiveTransferScreen(transferId: item.transferId),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          AppSurface(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Network Reachability', style: textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(
                  session.isHttpRunning
                      ? 'Listening on port ${session.httpPort} • UDP ${NetworkConstants.multicastGroup}:${NetworkConstants.discoveryPort}'
                      : 'Local HTTP server is offline.',
                  style: textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                if (session.interfaces.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: palette.warningSoft,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    child: Text(
                      'No active Wi-Fi, hotspot, or USB tethering IPv4 address detected. Connect to a local network so peers can reach this device.',
                      style: textTheme.bodySmall?.copyWith(
                        color: palette.textPrimary,
                      ),
                    ),
                  )
                else
                  for (final iface in session.interfaces)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          Icon(
                            iface.kind.icon,
                            size: 16,
                            color: palette.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${iface.name} • http://${iface.address}:${session.httpPort ?? NetworkConstants.preferredHttpPort}',
                              style: textTheme.bodySmall?.copyWith(
                                color: palette.textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Copy address',
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              final url =
                                  'http://${iface.address}:${session.httpPort ?? NetworkConstants.preferredHttpPort}';
                              Clipboard.setData(ClipboardData(text: url));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Copied $url')),
                              );
                            },
                            icon: const Icon(Icons.copy_rounded, size: 16),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
