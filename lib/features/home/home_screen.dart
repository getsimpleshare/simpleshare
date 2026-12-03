import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/router.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/core/constants/app_constants.dart';
import 'package:simpleshare/core/transfer/transfer_progress.dart';
import 'package:simpleshare/features/browser_sharing/presentation/browser_sharing_screen.dart';
import 'package:simpleshare/features/connections/domain/connection_record.dart';
import 'package:simpleshare/features/connections/presentation/connection_provider.dart';
import 'package:simpleshare/features/devices/device_identity_provider.dart';
import 'package:simpleshare/features/devices/edit_device_name_dialog.dart';
import 'package:simpleshare/features/devices/presentation/device_details_screen.dart';
import 'package:simpleshare/features/settings/settings_screen.dart';
import 'package:simpleshare/features/transfers/presentation/active_transfer_screen.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';
import 'package:simpleshare/shared/models/device_identity.dart';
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
    final activeTransfers =
        ref.watch(transferManagerStateProvider).asData?.value.activeSessions ??
        const <TransferSessionState>[];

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
                    _BrandHeader(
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
                    const SizedBox(height: 20),
                    if (activeTransfers.isNotEmpty) ...[
                      _ActiveTransferBanner(session: activeTransfers.first),
                      const SizedBox(height: 16),
                    ],
                    if (isWide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 6,
                            child: _IdentityCard(
                              identityAsync: identityAsync,
                              session: session,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 5,
                            child: _QuickActionsCard(onNavigate: onNavigate),
                          ),
                        ],
                      )
                    else ...[
                      _IdentityCard(
                        identityAsync: identityAsync,
                        session: session,
                      ),
                      const SizedBox(height: 16),
                      _QuickActionsCard(onNavigate: onNavigate),
                    ],
                    const SizedBox(height: 24),
                    SectionHeader(
                      title: 'Nearby Devices',
                      subtitle: 'Tap a peer to view details or pair',
                      trailing: TextButton.icon(
                        onPressed: () => onNavigate(AppDestination.devices),
                        icon: const Icon(Icons.radar_rounded, size: 18),
                        label: const Text('All Devices'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _NearbyPreview(
                      connectionAsync: connectionAsync,
                      onOpenDiscovery: () => onNavigate(AppDestination.devices),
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

class _BrandHeader extends StatelessWidget {
  const _BrandHeader({required this.session, required this.onOpenSettings});

  final LocalSessionState session;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final (label, tone) = _statusForSession(session);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const BrandLogo(size: 44, borderRadius: 12),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(AppConstants.appName, style: textTheme.headlineSmall),
              Text(AppConstants.tagline, style: textTheme.bodySmall),
            ],
          ),
        ),
        const SizedBox(width: 8),
        StatusPill(label: label, tone: tone),
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'Settings',
          onPressed: onOpenSettings,
          icon: const Icon(Icons.settings_outlined, size: 22),
        ),
      ],
    );
  }

  (String, StatusTone) _statusForSession(LocalSessionState session) {
    if (session.isStarting) return ('Starting...', StatusTone.neutral);
    if (session.errorMessage != null && !session.isHttpRunning) {
      return ('Offline', StatusTone.error);
    }
    if (session.interfaces.isEmpty) return ('No LAN', StatusTone.warning);
    if (session.isHttpRunning && session.isDiscoveryRunning) {
      return ('Ready on LAN', StatusTone.active);
    }
    return ('Partial', StatusTone.warning);
  }
}

class _ActiveTransferBanner extends StatelessWidget {
  const _ActiveTransferBanner({required this.session});

  final TransferSessionState session;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isOut = session.direction == TransferDirection.outgoing;
    return Card(
      color: AppColors.softMint,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  ActiveTransferScreen(transferId: session.transferId),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              const Icon(Icons.swap_horiz_rounded, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${isOut ? "Sending to" : "Receiving from"} ${session.peerDeviceName}',
                      style: textTheme.titleSmall?.copyWith(
                        color: AppColors.deepForest,
                      ),
                    ),
                    Text(
                      '${session.completedFiles}/${session.totalFiles} files • ${session.percentage}%',
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const Text(
                'View',
                style: TextStyle(
                  color: AppColors.primary,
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

class _IdentityCard extends ConsumerWidget {
  const _IdentityCard({required this.identityAsync, required this.session});

  final AsyncValue<DeviceIdentity> identityAsync;
  final LocalSessionState session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: identityAsync.when(
          loading: () => const SizedBox(
            height: 108,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) => Text('Failed to load device identity: $error'),
          data: (identity) {
            final primary = session.primaryInterface;
            final addressSummary = primary != null && session.httpPort != null
                ? '${primary.address}:${session.httpPort}'
                : session.httpPort != null
                ? 'Port ${session.httpPort}'
                : 'Server offline';

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.softMint,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        identity.platform.icon,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            identity.deviceName,
                            style: textTheme.titleMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${identity.platform.displayName} • Protocol v${identity.protocolVersion}',
                            style: textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Rename device',
                      onPressed: () => showEditDeviceNameDialog(
                        context,
                        ref,
                        identity.deviceName,
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(
                      primary?.kind.icon ?? Icons.lan_outlined,
                      size: 17,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        primary?.kind.label ?? 'Local Network',
                        style: textTheme.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        addressSummary,
                        textAlign: TextAlign.end,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.textPrimary,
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
      ),
    );
  }
}

class _QuickActionsCard extends StatelessWidget {
  const _QuickActionsCard({required this.onNavigate});

  final ValueChanged<AppDestination> onNavigate;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Quick Actions', style: textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Send files directly or keep this device ready to receive.',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _ActionTile(
                    icon: Icons.arrow_upward_rounded,
                    title: 'Send',
                    subtitle: 'Pick files',
                    isPrimary: true,
                    onTap: () => onNavigate(AppDestination.send),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ActionTile(
                    icon: Icons.arrow_downward_rounded,
                    title: 'Receive',
                    subtitle: 'Ready status',
                    isPrimary: false,
                    onTap: () => onNavigate(AppDestination.receive),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Browser Sharing')),
                        body: const BrowserSharingScreen(),
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.language_rounded, size: 18),
                label: const Text('Share via Browser (SimpleShare Web)'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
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
    final bg = isPrimary ? AppColors.primary : AppColors.softMint;
    final fg = isPrimary ? Colors.white : AppColors.deepForest;
    final subFg = isPrimary
        ? Colors.white.withValues(alpha: 0.85)
        : AppColors.textSecondary;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: fg, size: 22),
              const SizedBox(height: 10),
              Text(
                title,
                style: TextStyle(
                  color: fg,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NearbyPreview extends StatelessWidget {
  const _NearbyPreview({
    required this.connectionAsync,
    required this.onOpenDiscovery,
  });

  final AsyncValue<ConnectionManagerState> connectionAsync;
  final VoidCallback onOpenDiscovery;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return connectionAsync.when(
      loading: () => const Card(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (error, _) => Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text('Discovery error: $error'),
        ),
      ),
      data: (state) {
        final nearby = state.nearbyPeers;
        if (nearby.isEmpty) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
              child: Column(
                children: [
                  const Icon(
                    Icons.devices_rounded,
                    color: AppColors.primary,
                    size: 32,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'No nearby devices detected yet',
                    style: textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Open SimpleShare on another device on the same local network or connect from Devices.',
                    style: textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: onOpenDiscovery,
                    icon: const Icon(Icons.radar_rounded, size: 17),
                    label: const Text('Open Devices'),
                  ),
                ],
              ),
            ),
          );
        }

        final preview = nearby.take(4).toList(growable: false);
        return Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: preview.length,
            separatorBuilder: (_, _) => const Divider(),
            itemBuilder: (context, index) {
              final peer = preview[index];
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                leading: CircleAvatar(
                  backgroundColor: AppColors.softMint,
                  child: Icon(peer.platform.icon, color: AppColors.primary),
                ),
                title: Text(peer.deviceName, style: textTheme.titleSmall),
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
