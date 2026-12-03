import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/security/local_network_policy.dart';
import 'package:simpleshare/features/connections/presentation/connection_provider.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';

class ManualConnectionScreen extends ConsumerStatefulWidget {
  const ManualConnectionScreen({super.key});

  @override
  ConsumerState<ManualConnectionScreen> createState() =>
      _ManualConnectionScreenState();
}

class _ManualConnectionScreenState
    extends ConsumerState<ManualConnectionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _ipController = TextEditingController();
  final _portController = TextEditingController(
    text: NetworkConstants.preferredHttpPort.toString(),
  );
  final _sessionIdController = TextEditingController();
  final _tokenController = TextEditingController();
  bool _showPairingCodeFields = false;

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    _sessionIdController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  String? _validateIp(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Enter the peer device IPv4 address.';
    final parsed = InternetAddress.tryParse(trimmed);
    if (parsed == null || !LocalNetworkPolicy.isUsableIpv4(parsed)) {
      return 'Enter a valid local IPv4 address (e.g. 192.168.1.24).';
    }
    return null;
  }

  String? _validatePort(String? value) {
    final trimmed = value?.trim() ?? '';
    final port = int.tryParse(trimmed);
    if (port == null || port < 1 || port > 65535) {
      return 'Port must be between 1 and 65535.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final sessionId = _sessionIdController.text.trim();
    final token = _tokenController.text.trim();

    await ref
        .read(connectionManagerProvider)
        .connectManually(
          ipAddress: _ipController.text.trim(),
          port: int.parse(_portController.text.trim()),
          pairingSessionId: sessionId.isEmpty ? null : sessionId,
          pairingToken: token.isEmpty ? null : token,
        );
  }

  @override
  Widget build(BuildContext context) {
    final attempt = ref
        .watch(connectionStateProvider)
        .asData
        ?.value
        .activeAttempt;
    final textTheme = Theme.of(context).textTheme;
    final isBusy =
        attempt?.status == ConnectionStatus.connecting ||
        attempt?.status == ConnectionStatus.awaitingApproval;

    return Scaffold(
      appBar: AppBar(title: const Text('Manual Connection')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Connect by Local IP & Port',
                            style: textTheme.titleLarge,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Useful when your router or mobile hotspot blocks UDP multicast discovery.',
                            style: textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 18),
                          TextFormField(
                            controller: _ipController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Device IPv4 Address',
                              hintText: 'e.g. 192.168.1.24',
                            ),
                            validator: _validateIp,
                            enabled: !isBusy,
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _portController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'HTTP Port',
                              hintText: '45821',
                            ),
                            validator: _validatePort,
                            enabled: !isBusy,
                          ),
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: isBusy
                                  ? null
                                  : () => setState(() {
                                      _showPairingCodeFields =
                                          !_showPairingCodeFields;
                                    }),
                              icon: Icon(
                                _showPairingCodeFields
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                size: 18,
                              ),
                              label: const Text(
                                'Optional Pairing Session Code',
                              ),
                            ),
                          ),
                          if (_showPairingCodeFields) ...[
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _sessionIdController,
                              decoration: const InputDecoration(
                                labelText: 'Pairing Session ID (Optional)',
                              ),
                              enabled: !isBusy,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _tokenController,
                              decoration: const InputDecoration(
                                labelText: 'Pairing Token (Optional)',
                              ),
                              enabled: !isBusy,
                            ),
                          ],
                          const SizedBox(height: 20),
                          if (isBusy)
                            OutlinedButton(
                              onPressed: () => ref
                                  .read(connectionManagerProvider)
                                  .cancelActiveAttempt(),
                              child: const Text('Cancel Request'),
                            )
                          else
                            FilledButton.icon(
                              onPressed: _submit,
                              icon: const Icon(Icons.link_rounded, size: 18),
                              label: const Text('Connect'),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (attempt != null &&
                    attempt.method == ConnectionMethod.manual) ...[
                  const SizedBox(height: 16),
                  _AttemptStatusCard(attempt: attempt),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AttemptStatusCard extends StatelessWidget {
  const _AttemptStatusCard({required this.attempt});

  final dynamic attempt;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final status = attempt.status as ConnectionStatus;

    final (bg, fg, title, subtitle) = switch (status) {
      ConnectionStatus.connecting => (
        AppColors.softMint,
        AppColors.deepForest,
        'Connecting...',
        'Reaching ${attempt.targetLabel} on the local network.',
      ),
      ConnectionStatus.awaitingApproval => (
        AppColors.warningSoft,
        AppColors.warning,
        'Waiting for approval',
        'Accept the incoming connection request on ${attempt.targetLabel}.',
      ),
      ConnectionStatus.connected => (
        AppColors.successSoft,
        AppColors.success,
        'Connected',
        'Successfully paired with ${attempt.targetLabel}.',
      ),
      ConnectionStatus.failed => (
        AppColors.errorSoft,
        AppColors.error,
        'Connection failed',
        (attempt.errorMessage as String?) ?? 'Could not connect.',
      ),
      _ => (
        AppColors.surfaceSubtle,
        AppColors.textSecondary,
        status.label,
        attempt.targetLabel as String,
      ),
    };

    return Card(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            if (status == ConnectionStatus.connecting ||
                status == ConnectionStatus.awaitingApproval)
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.2, color: fg),
              )
            else
              Icon(
                status == ConnectionStatus.connected
                    ? Icons.check_circle_outline_rounded
                    : Icons.error_outline_rounded,
                color: fg,
              ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: textTheme.titleSmall?.copyWith(color: fg)),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: textTheme.bodySmall?.copyWith(color: fg),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
