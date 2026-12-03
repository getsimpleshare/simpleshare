import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/app/theme/app_spacing.dart';
import 'package:simpleshare/core/constants/app_constants.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/platform/windows_startup_helper.dart';
import 'package:simpleshare/features/connections/presentation/connection_provider.dart';
import 'package:simpleshare/features/devices/device_identity_provider.dart';
import 'package:simpleshare/features/devices/edit_device_name_dialog.dart';
import 'package:simpleshare/l10n/app_localizations.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';
import 'package:simpleshare/shared/utils/formatters.dart';
import 'package:simpleshare/shared/widgets/app_surface.dart';
import 'package:simpleshare/shared/widgets/brand_logo.dart';
import 'package:simpleshare/shared/widgets/section_header.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identityAsync = ref.watch(deviceIdentityProvider);
    final session = ref.watch(localSessionProvider);
    final platformInfo = ref.watch(platformInfoProvider);
    final settings = ref.watch(transferSettingsProvider);
    final transferManager = ref.read(transferManagerProvider);
    final transferState = ref.watch(transferManagerStateProvider).asData?.value;
    final connectionState = ref.watch(connectionStateProvider).asData?.value;
    final destAsync = ref.watch(destinationInfoProvider);
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context);

    return AppPageScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(
            title: 'Settings & Diagnostics',
            subtitle:
                'Device identity, local server status, and transfer preferences.',
          ),
          const SizedBox(height: AppSpacing.md),
          AppSurface(
            padding: const EdgeInsets.all(14),
            child: identityAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Text('Error: $error'),
              data: (identity) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Device Identity', style: textTheme.titleSmall),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Display Name'),
                    subtitle: Text(identity.deviceName),
                    trailing: OutlinedButton(
                      onPressed: () => showEditDeviceNameDialog(
                        context,
                        ref,
                        identity.deviceName,
                      ),
                      child: const Text('Edit'),
                    ),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Device ID'),
                    subtitle: Text(identity.deviceId),
                    trailing: IconButton(
                      tooltip: 'Copy Device ID',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: identity.deviceId),
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Device ID copied')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 17),
                    ),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Platform & Protocol'),
                    subtitle: Text(
                      '${identity.platform.displayName} • Protocol v${identity.protocolVersion}',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final cap in identity.capabilities)
                        Chip(label: Text(cap)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppSurface(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Networking Engine',
                        style: textTheme.titleSmall,
                      ),
                    ),
                    if (session.isHttpRunning || session.isDiscoveryRunning)
                      OutlinedButton(
                        onPressed: () =>
                            ref.read(localSessionProvider.notifier).stopAll(),
                        child: const Text('Stop'),
                      )
                    else
                      FilledButton(
                        onPressed: () =>
                            ref.read(localSessionProvider.notifier).startAll(),
                        child: const Text('Start'),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                _InfoRow(
                  label: 'Active Primary Interface',
                  value: session.primaryInterface != null
                      ? '${session.primaryInterface!.name} (${session.primaryInterface!.kind.label})'
                      : 'None',
                ),
                _InfoRow(
                  label: 'Local IPv4 Address',
                  value: session.primaryInterface?.address ?? 'Unavailable',
                ),
                _InfoRow(
                  label: 'Connected Peers',
                  value: '${connectionState?.connectedPeers.length ?? 0}',
                ),
                if (connectionState != null &&
                    connectionState.connectedPeers.isNotEmpty)
                  _InfoRow(
                    label: 'Primary Connected Peer',
                    value:
                        '${connectionState.connectedPeers.first.deviceName} (${connectionState.connectedPeers.first.ipAddress})',
                  ),
                _InfoRow(
                  label: 'Observed Transfer Throughput',
                  value: transferManager.peakObservedSpeed > 0
                      ? 'Avg ${Formatters.formatSpeed(transferManager.lastObservedAverageSpeed)} • Peak ${Formatters.formatSpeed(transferManager.peakObservedSpeed)}'
                      : 'No transfer measured yet',
                ),
                _InfoRow(
                  label: 'Local HTTP Server',
                  value: session.isHttpRunning
                      ? 'Running (port ${session.httpPort})'
                      : 'Stopped',
                ),
                _InfoRow(
                  label: 'UDP Multicast & Broadcast',
                  value: session.isDiscoveryRunning
                      ? '${NetworkConstants.multicastGroup}:${NetworkConstants.discoveryPort}'
                      : 'Inactive',
                ),
                if (platformInfo.isAndroid)
                  _InfoRow(
                    label: 'Android MulticastLock',
                    value: session.isMulticastLockHeld ? 'Held' : 'Released',
                  ),
                if (session.errorMessage != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    session.errorMessage!,
                    style: textTheme.bodySmall?.copyWith(color: palette.error),
                  ),
                ],
                const SizedBox(height: 10),
                const Divider(),
                const SizedBox(height: 10),
                Text('Detected IPv4 Interfaces', style: textTheme.bodySmall),
                const SizedBox(height: 6),
                if (session.interfaces.isEmpty)
                  Text('None detected', style: textTheme.bodyMedium)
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
                              '${iface.name} (${iface.kind.label})',
                              style: textTheme.bodySmall,
                            ),
                          ),
                          Text(
                            iface.address,
                            style: textTheme.bodySmall?.copyWith(
                              color: palette.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppSurface(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Transfer Preferences', style: textTheme.titleSmall),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Save Folder'),
                  subtitle: Text(
                    destAsync.asData?.value.label ?? 'Checking folder...',
                  ),
                  trailing: OutlinedButton(
                    onPressed: () async {
                      await ref
                          .read(fileSystemAdapterProvider)
                          .pickDestinationDirectory();
                      ref.invalidate(destinationInfoProvider);
                    },
                    child: const Text('Change'),
                  ),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Ready to Receive'),
                  subtitle: const Text(
                    'Allow local devices to send transfer offers.',
                  ),
                  value:
                      transferState?.receivingEnabled ??
                      transferManager.receivingEnabled,
                  onChanged: (enabled) =>
                      transferManager.setReceivingEnabled(enabled),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Transfer Notifications'),
                  subtitle: const Text(
                    'Show active background transfer notifications when supported.',
                  ),
                  value: settings.notificationsEnabled,
                  onChanged: (val) {
                    ref
                        .read(transferSettingsProvider.notifier)
                        .updateSettings(
                          settings.copyWith(notificationsEnabled: val),
                        );
                  },
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Smart Text Compression'),
                  subtitle: const Text(
                    'Compresses eligible text, code, and JSON files; skips media and archives.',
                  ),
                  value: settings.smartCompressionEnabled,
                  onChanged: (val) {
                    ref
                        .read(transferSettingsProvider.notifier)
                        .updateSettings(
                          settings.copyWith(smartCompressionEnabled: val),
                        );
                  },
                ),
                const Divider(),
                _PreferenceSelectTile<int>(
                  title: 'Maximum Simultaneous Transfers',
                  value: settings.maxConcurrentFiles,
                  items: const [
                    DropdownMenuItem(value: 2, child: Text('2')),
                    DropdownMenuItem(value: 4, child: Text('4 (Default)')),
                    DropdownMenuItem(value: 6, child: Text('6')),
                  ],
                  onChanged: (val) {
                    if (val == null) return;
                    ref
                        .read(transferSettingsProvider.notifier)
                        .updateSettings(
                          settings.copyWith(maxConcurrentFiles: val),
                        );
                  },
                ),
                const Divider(),
                _PreferenceSelectTile<int>(
                  title: 'Browser Session Expiration',
                  value: settings.browserSessionMinutes,
                  items: const [
                    DropdownMenuItem(value: 15, child: Text('15 minutes')),
                    DropdownMenuItem(value: 30, child: Text('30 minutes')),
                    DropdownMenuItem(value: 60, child: Text('60 minutes')),
                  ],
                  onChanged: (val) {
                    if (val == null) return;
                    ref
                        .read(transferSettingsProvider.notifier)
                        .updateSettings(
                          settings.copyWith(browserSessionMinutes: val),
                        );
                  },
                ),
                const Divider(),
                _PreferenceSelectTile<String>(
                  title: l10n.themeSetting,
                  value: settings.themeMode,
                  items: [
                    DropdownMenuItem(
                      value: 'system',
                      child: Text(l10n.themeSystem),
                    ),
                    DropdownMenuItem(
                      value: 'light',
                      child: Text(l10n.themeLight),
                    ),
                    DropdownMenuItem(
                      value: 'dark',
                      child: Text(l10n.themeDark),
                    ),
                  ],
                  onChanged: (val) {
                    if (val == null) return;
                    ref
                        .read(transferSettingsProvider.notifier)
                        .updateSettings(settings.copyWith(themeMode: val));
                  },
                ),
                const Divider(),
                _PreferenceSelectTile<String>(
                  title: l10n.languageSetting,
                  value: settings.localeCode,
                  items: [
                    DropdownMenuItem(
                      value: 'system',
                      child: Text(l10n.languageSystem),
                    ),
                    DropdownMenuItem(
                      value: 'en',
                      child: Text(l10n.languageEnglish),
                    ),
                    DropdownMenuItem(
                      value: 'hi',
                      child: Text(l10n.languageHindi),
                    ),
                  ],
                  onChanged: (val) {
                    if (val == null) return;
                    ref
                        .read(transferSettingsProvider.notifier)
                        .updateSettings(settings.copyWith(localeCode: val));
                  },
                ),
                if (platformInfo.isWindows) ...[
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Start SimpleShare on Windows Login'),
                    subtitle: const Text(
                      'User-level startup for desktop builds.',
                    ),
                    value: settings.windowsStartOnLogin,
                    onChanged: (val) async {
                      await WindowsStartupHelper.setEnabled(val);
                      await ref
                          .read(transferSettingsProvider.notifier)
                          .updateSettings(
                            settings.copyWith(windowsStartOnLogin: val),
                          );
                    },
                  ),
                ],
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Recent Devices History'),
                  subtitle: const Text(
                    'Clears recent send timestamps without unpairing.',
                  ),
                  trailing: OutlinedButton(
                    onPressed: () async {
                      await ref
                          .read(connectionManagerProvider)
                          .clearRecentHistory();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Recent device history cleared'),
                          ),
                        );
                      }
                    },
                    child: const Text('Clear'),
                  ),
                ),
                const Divider(),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(top: 4),
                  title: Text(
                    'Advanced Performance Tuning',
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Stream Buffer Size'),
                      trailing: DropdownButton<int>(
                        value: settings.chunkSizeBytes,
                        items: const [
                          DropdownMenuItem(
                            value: 262144,
                            child: Text('256 KiB'),
                          ),
                          DropdownMenuItem(
                            value: 524288,
                            child: Text('512 KiB (Recommended)'),
                          ),
                          DropdownMenuItem(
                            value: 1048576,
                            child: Text('1 MiB'),
                          ),
                        ],
                        onChanged: (val) {
                          if (val == null) return;
                          ref
                              .read(transferSettingsProvider.notifier)
                              .updateSettings(
                                settings.copyWith(chunkSizeBytes: val),
                              );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppSurface(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const BrandLogo(size: 36, borderRadius: 9),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(AppConstants.appName, style: textTheme.titleSmall),
                      Text(
                        '${AppConstants.tagline} Offline peer-to-peer local network sharing.',
                        style: textTheme.bodySmall,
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

class _PreferenceSelectTile<T> extends StatelessWidget {
  const _PreferenceSelectTile({
    required this.title,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String title;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final dropdown = DropdownButton<T>(
          value: value,
          isDense: true,
          items: items,
          onChanged: onChanged,
        );

        if (constraints.maxWidth < 340) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: textTheme.bodyLarge),
                const SizedBox(height: 6),
                dropdown,
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(child: Text(title, style: textTheme.bodyLarge)),
              const SizedBox(width: 12),
              dropdown,
            ],
          ),
        );
      },
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: Text(
              label,
              style: textTheme.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                color: palette.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
