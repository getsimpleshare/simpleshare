import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/app/theme/app_spacing.dart';
import 'package:simpleshare/features/browser_sharing/domain/browser_session.dart';
import 'package:simpleshare/shared/widgets/app_surface.dart';
import 'package:simpleshare/shared/widgets/brand_logo.dart';
import 'package:simpleshare/shared/widgets/section_header.dart';
import 'package:simpleshare/shared/widgets/status_pill.dart';

/// Native Android & Windows UI for starting, sharing, monitoring, and revoking
/// local SimpleShare Web browser-sharing sessions.
class BrowserSharingScreen extends ConsumerStatefulWidget {
  const BrowserSharingScreen({super.key});

  @override
  ConsumerState<BrowserSharingScreen> createState() =>
      _BrowserSharingScreenState();
}

class _BrowserSharingScreenState extends ConsumerState<BrowserSharingScreen> {
  String? _selectedIp;
  Timer? _countdownTimer;
  Duration _remaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _refreshRemaining();
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _refreshRemaining() {
    final session = ref.read(browserSharingStateProvider).asData?.value.session;
    if (session == null || !mounted) return;
    final diff = session.expiresAt.difference(DateTime.now().toUtc());
    setState(() {
      _remaining = diff.isNegative ? Duration.zero : diff;
    });
  }

  Future<void> _startSession(String ipAddress, int port) async {
    final session = await ref
        .read(browserSessionManagerProvider)
        .startSession(ipAddress: ipAddress, port: port);
    if (!mounted) return;
    setState(() {
      _selectedIp = ipAddress;
      _remaining = session.expiresAt.difference(DateTime.now().toUtc());
    });
  }

  Future<void> _stopSession() async {
    await ref.read(browserSessionManagerProvider).stopSession();
    if (mounted) {
      setState(() => _remaining = Duration.zero);
    }
  }

  @override
  Widget build(BuildContext context) {
    final localSession = ref.watch(localSessionProvider);
    final browserAsync = ref.watch(browserSharingStateProvider);
    final shareHelper = ref.watch(androidShareHelperProvider);
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    final interfaces = localSession.interfaces;
    final port = localSession.httpPort;
    final browserState =
        browserAsync.asData?.value ?? const BrowserSharingState();
    final activeSession = browserState.session;

    if (activeSession != null && _remaining == Duration.zero) {
      final diff = activeSession.expiresAt.difference(DateTime.now().toUtc());
      if (!diff.isNegative) _remaining = diff;
    }

    return AppPageScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Browser Sharing (SimpleShare Web)',
            subtitle:
                'Share with any device over Chrome or Edge without installing the app.',
            trailing: StatusPill(
              label: activeSession != null ? 'Active' : 'Inactive',
              tone: activeSession != null
                  ? StatusTone.active
                  : StatusTone.neutral,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (interfaces.isEmpty || port == null || port <= 0)
            AppEmptyState(
              icon: Icons.wifi_off_rounded,
              title: 'Local network required for Browser Sharing',
              subtitle:
                  'Connect to Wi-Fi, mobile hotspot, or USB tethering so other devices on your network can open the local URL.',
              actions: [
                FilledButton(
                  onPressed: () =>
                      ref.read(localSessionProvider.notifier).startAll(),
                  child: const Text('Refresh Network'),
                ),
              ],
            )
          else if (activeSession == null)
            AppSurface(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const BrandLogo(size: 36, borderRadius: 9),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Start a temporary local web session',
                          style: textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Generates a local QR code, URL, and 6-digit pairing code. All transfers still require approval and SHA-256 verification.',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (interfaces.length > 1) ...[
                    Text('Network Interface', style: textTheme.titleSmall),
                    const SizedBox(height: 8),
                    for (final iface in interfaces)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () =>
                              setState(() => _selectedIp = iface.address),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  (_selectedIp ?? interfaces.first.address) ==
                                      iface.address
                                  ? palette.softMint
                                  : palette.background,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color:
                                    (_selectedIp ?? interfaces.first.address) ==
                                        iface.address
                                    ? palette.primary
                                    : palette.border,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  (_selectedIp ?? interfaces.first.address) ==
                                          iface.address
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off,
                                  size: 18,
                                  color:
                                      (_selectedIp ??
                                              interfaces.first.address) ==
                                          iface.address
                                      ? palette.primary
                                      : palette.textSecondary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    '${iface.name} (${iface.address})',
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                  ],
                  FilledButton.icon(
                    onPressed: () => _startSession(
                      _selectedIp ?? interfaces.first.address,
                      port,
                    ),
                    icon: const Icon(Icons.language_rounded, size: 18),
                    label: const Text('Start Browser Sharing'),
                  ),
                ],
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 700;
                final qrCard = _SessionQrCard(
                  session: activeSession,
                  remaining: _remaining,
                );
                final infoCard = _SessionInfoCard(
                  session: activeSession,
                  canNativeShare: shareHelper.isSupported,
                  onCopyUrl: () {
                    Clipboard.setData(
                      ClipboardData(text: activeSession.baseUrl),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Copied ${activeSession.baseUrl}'),
                      ),
                    );
                  },
                  onShareUrl: () async {
                    await shareHelper.shareText(
                      'Open SimpleShare Web: ${activeSession.baseUrl}\nPairing code: ${activeSession.accessCode}',
                    );
                  },
                  onStop: _stopSession,
                );

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isWide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: qrCard),
                          const SizedBox(width: 16),
                          Expanded(flex: 6, child: infoCard),
                        ],
                      )
                    else ...[
                      qrCard,
                      const SizedBox(height: 16),
                      infoCard,
                    ],
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Connected Browser Clients (${browserState.clients.length})',
                      style: textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    if (browserState.clients.isEmpty)
                      AppSurface(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Text(
                          'No browser clients connected yet. Scan the QR code or open ${activeSession.baseUrl} in Chrome or Edge.',
                          style: textTheme.bodySmall,
                        ),
                      )
                    else
                      AppSurface(
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: browserState.clients.length,
                          separatorBuilder: (_, _) => const Divider(),
                          itemBuilder: (context, index) {
                            final client = browserState.clients[index];
                            return ListTile(
                              leading: const AppIconBadge(
                                icon: Icons.language_rounded,
                                size: 36,
                                iconSize: 18,
                              ),
                              title: Text(
                                client.clientName,
                                style: textTheme.titleSmall,
                              ),
                              subtitle: Text(
                                '${client.remoteIp} • ${client.isWebSocketConnected ? "Live events active" : "HTTP connected"}',
                                style: textTheme.bodySmall,
                              ),
                              trailing: TextButton(
                                onPressed: () async {
                                  await ref
                                      .read(transferManagerProvider)
                                      .cancelBrowserClientTransfers(
                                        client.clientId,
                                      );
                                  await ref
                                      .read(browserSessionManagerProvider)
                                      .disconnectClient(client.clientId);
                                },
                                child: const Text('Disconnect'),
                              ),
                            );
                          },
                        ),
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

class _SessionQrCard extends StatelessWidget {
  const _SessionQrCard({required this.session, required this.remaining});

  final BrowserShareSession session;
  final Duration remaining;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final mins = remaining.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = remaining.inSeconds.remainder(60).toString().padLeft(2, '0');

    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: QrImageView(
              data: session.qrShareUrl,
              version: QrVersions.auto,
              size: 200,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: AppColors.deepForest,
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Session expires in $mins:$secs',
            style: textTheme.titleSmall?.copyWith(color: palette.primary),
          ),
          const SizedBox(height: 4),
          Text(
            'Scan with your phone camera to open SimpleShare Web automatically.',
            style: textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _SessionInfoCard extends StatelessWidget {
  const _SessionInfoCard({
    required this.session,
    required this.canNativeShare,
    required this.onCopyUrl,
    required this.onShareUrl,
    required this.onStop,
  });

  final BrowserShareSession session;
  final bool canNativeShare;
  final VoidCallback onCopyUrl;
  final VoidCallback onShareUrl;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Manual Browser Access', style: textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            'Or open this local address in Chrome or Edge and enter the 6-digit pairing code:',
            style: textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: palette.surfaceSubtle,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: SelectableText(
              session.baseUrl,
              style: textTheme.titleSmall?.copyWith(color: palette.deepForest),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text('6-digit Pairing Code:', style: textTheme.bodyMedium),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: palette.softMint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  session.accessCode,
                  style: textTheme.titleMedium?.copyWith(
                    color: palette.deepForest,
                    letterSpacing: 3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: onCopyUrl,
                icon: const Icon(Icons.copy_rounded, size: 17),
                label: const Text('Copy URL'),
              ),
              if (canNativeShare)
                OutlinedButton.icon(
                  onPressed: onShareUrl,
                  icon: const Icon(Icons.share_rounded, size: 17),
                  label: const Text('Share URL'),
                ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: palette.error),
                onPressed: onStop,
                icon: const Icon(Icons.stop_circle_outlined, size: 18),
                label: const Text('Stop Sharing'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
