import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/router.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/app/theme/app_spacing.dart';
import 'package:simpleshare/core/constants/app_constants.dart';
import 'package:simpleshare/core/transfer/transfer_progress.dart';
import 'package:simpleshare/features/browser_sharing/presentation/browser_sharing_screen.dart';
import 'package:simpleshare/features/connections/domain/connection_record.dart';
import 'package:simpleshare/features/connections/presentation/connection_provider.dart';
import 'package:simpleshare/features/connections/presentation/manual_connection_screen.dart';
import 'package:simpleshare/features/devices/device_identity_provider.dart';
import 'package:simpleshare/features/devices/edit_device_name_dialog.dart';
import 'package:simpleshare/features/devices/presentation/device_details_screen.dart';
import 'package:simpleshare/features/pairing/presentation/qr_pairing_screen.dart';
import 'package:simpleshare/features/settings/settings_screen.dart';
import 'package:simpleshare/features/transfers/presentation/active_transfer_screen.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
import 'package:simpleshare/shared/utils/session_status_ui.dart';
import 'package:simpleshare/shared/widgets/app_surface.dart';
import 'package:simpleshare/shared/widgets/brand_logo.dart';
import 'package:simpleshare/shared/widgets/connection_status_badge.dart';
import 'package:simpleshare/shared/widgets/section_header.dart';
import 'package:simpleshare/shared/widgets/status_pill.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.onNavigate});

  final ValueChanged<AppDestination> onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identityAsync = ref.watch(deviceIdentityProvider);
    final session = ref.watch(localSessionProvider);
    final connectionAsync = ref.watch(connectionStateProvider);
    final transferState = ref.watch(transferManagerStateProvider).asData?.value;
    final activeTransfers =
        transferState?.activeSessions ?? const <TransferSessionState>[];
    final receivingEnabled = transferState?.receivingEnabled ?? true;

    return AppPageScrollView(
      onRefresh: () =>
          ref.read(localSessionProvider.notifier).refreshNetworkAndAnnounce(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 640;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CompactHeader(
                session: session,
                onOpenSettings: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Settings')),
                        body: const SettingsScreen(),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.md),
              if (activeTransfers.isNotEmpty) ...[
                _ActiveTransferStrip(session: activeTransfers.first),
                const SizedBox(height: AppSpacing.md),
              ],
              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _QuickActionsRow(
                            session: session,
                            receivingEnabled: receivingEnabled,
                            onSendTap: () => onNavigate(AppDestination.send),
                            onReceiveTap: () =>
                                onNavigate(AppDestination.receive),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _BrowserSharingTile(
                            onTap: () => _openBrowserSharing(context),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      flex: 5,
                      child: _ThisDeviceCard(
                        identityAsync: identityAsync,
                        session: session,
                      ),
                    ),
                  ],
                )
              else ...[
                _QuickActionsRow(
                  session: session,
                  receivingEnabled: receivingEnabled,
                  onSendTap: () => onNavigate(AppDestination.send),
                  onReceiveTap: () => onNavigate(AppDestination.receive),
                ),
                const SizedBox(height: AppSpacing.sm),
                _BrowserSharingTile(onTap: () => _openBrowserSharing(context)),
                const SizedBox(height: AppSpacing.sm),
                _ThisDeviceCard(identityAsync: identityAsync, session: session),
              ],
              const SizedBox(height: AppSpacing.lg),
              SectionHeader(
                title: 'Nearby Devices',
                subtitle: 'Tap a device to view details and pair',
                trailing: TextButton.icon(
                  onPressed: () => onNavigate(AppDestination.devices),
                  icon: const Icon(Icons.radar_rounded, size: 17),
                  label: const Text('All Devices'),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              _NearbyDevicesList(
                connectionAsync: connectionAsync,
                onOpenQr: () => _openQrPairing(context),
                onOpenManual: () => _openManualConnect(context),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openBrowserSharing(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('SimpleShare Web')),
          body: const BrowserSharingScreen(),
        ),
      ),
    );
  }

  void _openQrPairing(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('QR Pairing')),
          body: const QrPairingScreen(),
        ),
      ),
    );
  }

  void _openManualConnect(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ManualConnectionScreen()),
    );
  }
}

class _CompactHeader extends StatelessWidget {
  const _CompactHeader({required this.session, required this.onOpenSettings});

  final LocalSessionState session;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final (label, tone) = SessionStatusUi.summarizeLan(session);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const BrandLogo(size: 38, borderRadius: 10),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(AppConstants.appName, style: textTheme.titleLarge),
              Text(
                AppConstants.tagline,
                style: textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: StatusPill(label: label, tone: tone),
        ),
        const SizedBox(width: 2),
        IconButton(
          tooltip: 'Settings',
          visualDensity: VisualDensity.compact,
          onPressed: onOpenSettings,
          icon: const Icon(Icons.settings_outlined, size: 20),
        ),
      ],
    );
  }
}

class _ActiveTransferStrip extends StatelessWidget {
  const _ActiveTransferStrip({required this.session});

  final TransferSessionState session;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final isOut = session.direction == TransferDirection.outgoing;
    return Material(
      color: palette.softMint,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  ActiveTransferScreen(transferId: session.transferId),
            ),
          );
        },
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(color: palette.borderStrong),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(Icons.swap_horiz_rounded, color: palette.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${isOut ? "Sending to" : "Receiving from"} ${session.peerDeviceName}',
                      style: textTheme.titleSmall?.copyWith(
                        color: palette.deepForest,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${session.completedFiles}/${session.totalFiles} files • ${session.percentage}%',
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Text(
                'View',
                style: TextStyle(
                  color: palette.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionsRow extends StatelessWidget {
  const _QuickActionsRow({
    required this.session,
    required this.receivingEnabled,
    required this.onSendTap,
    required this.onReceiveTap,
  });

  final LocalSessionState session;
  final bool receivingEnabled;
  final VoidCallback onSendTap;
  final VoidCallback onReceiveTap;

  @override
  Widget build(BuildContext context) {
    final (rxStatus, _) = SessionStatusUi.summarizeReceiver(
      session: session,
      receivingEnabled: receivingEnabled,
    );

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _QuickActionTile(
              icon: Icons.upload_rounded,
              title: 'Send',
              subtitle: 'Files, folders or text',
              isPrimary: true,
              onTap: onSendTap,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: _QuickActionTile(
              icon: Icons.download_rounded,
              title: 'Receive',
              subtitle: rxStatus,
              isPrimary: false,
              onTap: onReceiveTap,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isPrimary,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool isPrimary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final bg = isPrimary ? palette.primaryFill : palette.surface;
    final borderColor = isPrimary ? palette.primaryFill : palette.borderStrong;
    final iconBg = isPrimary
        ? Colors.white.withValues(alpha: 0.16)
        : palette.softMint;
    final fg = isPrimary ? Colors.white : palette.textPrimary;
    final iconFg = isPrimary ? Colors.white : palette.primary;
    final subFg = isPrimary
        ? Colors.white.withValues(alpha: 0.85)
        : palette.textSecondary;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(color: borderColor),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, color: iconFg, size: 19),
              ),
              const SizedBox(height: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: fg,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.1,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: subFg,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrowserSharingTile extends StatelessWidget {
  const _BrowserSharingTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(color: palette.border),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              const AppIconBadge(
                icon: Icons.language_rounded,
                size: 34,
                iconSize: 18,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('SimpleShare Web', style: textTheme.titleSmall),
                    Text(
                      'Share via browser using a local QR code',
                      style: textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Open',
                style: textTheme.labelMedium?.copyWith(color: palette.primary),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: palette.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThisDeviceCard extends ConsumerWidget {
  const _ThisDeviceCard({required this.identityAsync, required this.session});

  final AsyncValue<DeviceIdentity> identityAsync;
  final LocalSessionState session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return AppSurface(
      padding: const EdgeInsets.all(14),
      child: identityAsync.when(
        loading: () => const SizedBox(
          height: 68,
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
        error: (error, _) => Text('Device info error: $error'),
        data: (identity) {
          final primary = session.primaryInterface;
          final endpointText = primary != null && session.httpPort != null
              ? '${primary.address}:${session.httpPort}'
              : session.httpPort != null
              ? 'Port ${session.httpPort} (waiting for LAN)'
              : 'Server offline';

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppIconBadge(
                    icon: identity.platform.icon,
                    size: 36,
                    iconSize: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          identity.deviceName,
                          style: textTheme.titleSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${identity.platform.displayName} • Protocol v${identity.protocolVersion}',
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit device name',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => showEditDeviceNameDialog(
                      context,
                      ref,
                      identity.deviceName,
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    primary?.kind.icon ?? Icons.lan_outlined,
                    size: 15,
                    color: palette.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      primary?.kind.label ?? 'Network unavailable',
                      style: textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      endpointText,
                      textAlign: TextAlign.end,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _NearbyDevicesList extends StatelessWidget {
  const _NearbyDevicesList({
    required this.connectionAsync,
    required this.onOpenQr,
    required this.onOpenManual,
  });

  final AsyncValue<ConnectionManagerState> connectionAsync;
  final VoidCallback onOpenQr;
  final VoidCallback onOpenManual;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return connectionAsync.when(
      loading: () => const AppSurface(
        padding: EdgeInsets.all(20),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      error: (error, _) => AppSurface(
        padding: const EdgeInsets.all(14),
        child: Text('Discovery error: $error'),
      ),
      data: (state) {
        final nearby = state.nearbyPeers;
        if (nearby.isEmpty) {
          return AppEmptyState(
            icon: Icons.radar_rounded,
            title: 'No nearby devices yet',
            subtitle:
                'Open SimpleShare on another device on the same local network, or connect directly.',
            actions: [
              OutlinedButton.icon(
                onPressed: onOpenQr,
                icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                label: const Text('QR Pair'),
              ),
              OutlinedButton.icon(
                onPressed: onOpenManual,
                icon: const Icon(Icons.dialpad_rounded, size: 16),
                label: const Text('Manual IP'),
              ),
            ],
          );
        }

        final preview = nearby.take(5).toList(growable: false);
        return AppSurface(
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: preview.length,
            separatorBuilder: (_, _) => const Divider(),
            itemBuilder: (context, index) {
              final peer = preview[index];
              return ListTile(
                leading: AppIconBadge(
                  icon: peer.platform.icon,
                  size: 36,
                  iconSize: 18,
                ),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        peer.displayLabel,
                        style: textTheme.titleSmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: peer.isNearby
                            ? AppColors.of(context).success
                            : AppColors.of(context).textSecondary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
                subtitle: Text(
                  '${peer.platform.displayName} • ${peer.endpointLabel}',
                  style: textTheme.bodySmall,
                ),
                trailing: ConnectionStatusBadge(status: peer.status),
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
            },
          ),
        );
      },
    );
  }
}
