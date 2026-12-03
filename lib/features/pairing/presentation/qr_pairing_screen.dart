import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/features/connections/presentation/manual_connection_screen.dart';
import 'package:simpleshare/features/devices/device_identity_provider.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/features/pairing/presentation/qr_scanner_screen.dart';
import 'package:simpleshare/shared/widgets/section_header.dart';

class QrPairingScreen extends ConsumerStatefulWidget {
  const QrPairingScreen({super.key});

  @override
  ConsumerState<QrPairingScreen> createState() => _QrPairingScreenState();
}

class _QrPairingScreenState extends ConsumerState<QrPairingScreen> {
  LocalQrSession? _session;
  String? _selectedIp;
  Timer? _countdownTimer;
  Duration _remaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _updateCountdown();
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _updateCountdown() {
    final session = _session;
    if (session == null || !mounted) return;

    final diff = session.payload.expiresAtDateTime.difference(
      DateTime.now().toUtc(),
    );
    setState(() {
      _remaining = diff.isNegative ? Duration.zero : diff;
    });
  }

  void _generateSession(String ipAddress, int port) {
    final manager = ref.read(pairingSessionManagerProvider);
    final created = manager.createQrSession(ipAddress: ipAddress, port: port);
    setState(() {
      _selectedIp = ipAddress;
      _session = created;
      _remaining = created.payload.expiresAtDateTime.difference(
        DateTime.now().toUtc(),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final sessionState = ref.watch(localSessionProvider);
    final identityReady = ref.watch(deviceIdentityProvider).hasValue;
    final platformInfo = ref.watch(platformInfoProvider);
    final textTheme = Theme.of(context).textTheme;

    final interfaces = sessionState.interfaces;
    final port = sessionState.httpPort;

    if (identityReady &&
        interfaces.isNotEmpty &&
        port != null &&
        port > 0 &&
        (_session == null ||
            (_selectedIp != null &&
                !interfaces.any((i) => i.address == _selectedIp)))) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _generateSession(interfaces.first.address, port);
      });
    }

    final activeSession = _session;
    final isExpired = activeSession != null && _remaining == Duration.zero;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: 'QR Pairing',
                subtitle: 'Single-use, time-limited local pairing session.',
                trailing: Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ManualConnectionScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.dialpad_rounded, size: 17),
                      label: const Text('Manual IP'),
                    ),
                    if (platformInfo.isAndroid)
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const QrScannerScreen(),
                            ),
                          );
                        },
                        icon: const Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 18,
                        ),
                        label: const Text('Scan QR'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (interfaces.isEmpty || port == null || port <= 0)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.wifi_off_rounded,
                          size: 38,
                          color: AppColors.warning,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Local network required for QR pairing',
                          style: textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Connect to Wi-Fi, mobile hotspot, or USB tethering and ensure the local HTTP server is running before generating a pairing QR code.',
                          style: textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => ref
                              .read(localSessionProvider.notifier)
                              .startAll(),
                          child: const Text('Refresh Network'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth >= 700;
                    final qrCard = _QrDisplayCard(
                      session: activeSession,
                      remaining: _remaining,
                      isExpired: isExpired,
                      onRegenerate: () => _generateSession(
                        _selectedIp ?? interfaces.first.address,
                        port,
                      ),
                    );
                    final detailsCard = _QrSessionControlsCard(
                      interfaces: interfaces,
                      selectedIp: _selectedIp ?? interfaces.first.address,
                      port: port,
                      session: activeSession,
                      isAndroid: platformInfo.isAndroid,
                      onSelectIp: (ip) => _generateSession(ip, port),
                      onOpenScanner: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const QrScannerScreen(),
                          ),
                        );
                      },
                    );

                    if (isWide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: qrCard),
                          const SizedBox(width: 16),
                          Expanded(flex: 5, child: detailsCard),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        qrCard,
                        const SizedBox(height: 16),
                        detailsCard,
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

class _QrDisplayCard extends StatelessWidget {
  const _QrDisplayCard({
    required this.session,
    required this.remaining,
    required this.isExpired,
    required this.onRegenerate,
  });

  final LocalQrSession? session;
  final Duration remaining;
  final bool isExpired;
  final VoidCallback onRegenerate;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final minutes = remaining.inMinutes
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    final seconds = remaining.inSeconds
        .remainder(60)
        .toString()
        .padLeft(2, '0');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            if (session == null)
              const SizedBox(
                height: 220,
                child: Center(child: CircularProgressIndicator()),
              )
            else
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isExpired ? AppColors.error : AppColors.border,
                    width: 1.5,
                  ),
                ),
                child: Opacity(
                  opacity: isExpired ? 0.25 : 1.0,
                  child: QrImageView(
                    data: session!.payload.toJsonString(),
                    version: QrVersions.auto,
                    size: 210,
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
              ),
            const SizedBox(height: 16),
            Text(
              isExpired ? 'QR code expired' : 'Expires in $minutes:$seconds',
              style: textTheme.titleSmall?.copyWith(
                color: isExpired ? AppColors.error : AppColors.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Single-use token • Connection requires your approval',
              style: textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onRegenerate,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Regenerate QR Code'),
            ),
          ],
        ),
      ),
    );
  }
}

class _QrSessionControlsCard extends StatelessWidget {
  const _QrSessionControlsCard({
    required this.interfaces,
    required this.selectedIp,
    required this.port,
    required this.session,
    required this.isAndroid,
    required this.onSelectIp,
    required this.onOpenScanner,
  });

  final List<dynamic> interfaces;
  final String selectedIp;
  final int port;
  final LocalQrSession? session;
  final bool isAndroid;
  final ValueChanged<String> onSelectIp;
  final VoidCallback onOpenScanner;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pairing Session Info', style: textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              'Scan this QR code from another SimpleShare device on the same local network.',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            Text('Local Interface', style: textTheme.titleSmall),
            const SizedBox(height: 8),
            for (final iface in interfaces)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onSelectIp(iface.address as String),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: iface.address == selectedIp
                          ? AppColors.softMint
                          : AppColors.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: iface.address == selectedIp
                            ? AppColors.primary
                            : AppColors.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          iface.address == selectedIp
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          size: 18,
                          color: iface.address == selectedIp
                              ? AppColors.primary
                              : AppColors.textSecondary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${iface.name} • ${iface.address}:$port',
                            style: textTheme.bodyMedium?.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (session != null) ...[
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 12),
              Text('Manual Pairing Credentials', style: textTheme.titleSmall),
              const SizedBox(height: 6),
              Text(
                'Session: ${session!.payload.pairingSessionId}',
                style: textTheme.bodySmall,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(
                        text:
                            '${session!.payload.ip}:${session!.payload.port}\n'
                            'Session: ${session!.payload.pairingSessionId}\n'
                            'Token: ${session!.payload.pairingToken}',
                      ),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Session credentials copied'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copy Session Code'),
                ),
              ),
            ],
            if (!isAndroid) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'On Windows, you can display this QR code for Android devices to scan, or connect to another device using Manual IP.',
                  style: textTheme.bodySmall,
                ),
              ),
            ] else ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onOpenScanner,
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: const Text('Open QR Scanner'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
