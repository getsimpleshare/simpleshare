import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/core/transfer/transfer_progress.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';
import 'package:simpleshare/shared/utils/formatters.dart';
import 'package:simpleshare/shared/widgets/status_pill.dart';

/// Displays real-time transfer progress (Screen D) and transitions cleanly
/// into the completion/summary state (Screen E) once finished.
class ActiveTransferScreen extends ConsumerWidget {
  const ActiveTransferScreen({super.key, required this.transferId});

  final String transferId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final managerState = ref.watch(transferManagerStateProvider).asData?.value;
    final session = managerState?.findSession(transferId);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          session == null
              ? 'Transfer'
              : session.status.isTerminal
              ? 'Transfer Summary'
              : session.direction == TransferDirection.outgoing
              ? 'Sending Files'
              : 'Receiving Files',
        ),
      ),
      body: session == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Transfer session not found.',
                      style: textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Go Back'),
                    ),
                  ],
                ),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (session.status.isTerminal)
                        _CompletionSummarySection(session: session)
                      else
                        _LiveProgressSection(session: session),
                      const SizedBox(height: 22),
                      Text(
                        'Files (${session.completedFiles}/${session.totalFiles})',
                        style: textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      const Divider(),
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: session.files.length,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (context, index) {
                          final file = session.files[index];
                          return _TransferFileRow(file: file);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _LiveProgressSection extends ConsumerWidget {
  const _LiveProgressSection({required this.session});

  final TransferSessionState session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final manager = ref.read(transferManagerProvider);
    final current = session.currentFile;
    final isOutgoing = session.direction == TransferDirection.outgoing;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.softMint,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    session.peerPlatform.icon,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${isOutgoing ? "To" : "From"} ${session.peerDeviceName}',
                        style: textTheme.titleMedium,
                      ),
                      Text(
                        '${session.peerPlatform.displayName} • ${session.peerIp}:${session.peerPort}',
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                StatusPill(
                  label: session.status.label,
                  tone: session.status == TransferSessionStatus.paused
                      ? StatusTone.warning
                      : StatusTone.active,
                ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${session.percentage}%',
                  style: textTheme.headlineSmall?.copyWith(
                    color: AppColors.primary,
                    fontSize: 28,
                  ),
                ),
                const Spacer(),
                Text(
                  '${Formatters.formatBytes(session.bytesTransferred)} / ${Formatters.formatBytes(session.totalBytes)}',
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                minHeight: 8,
                value:
                    session.status == TransferSessionStatus.preparing ||
                        session.status == TransferSessionStatus.awaitingApproval
                    ? null
                    : session.progressFraction,
                backgroundColor: AppColors.softMint,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 18,
              runSpacing: 8,
              children: [
                _MetricChip(
                  label: 'Current Speed',
                  value: Formatters.formatSpeed(session.speedBytesPerSec),
                ),
                _MetricChip(
                  label: 'Average Speed',
                  value: Formatters.formatSpeed(
                    session.averageSpeedBytesPerSec,
                  ),
                ),
                _MetricChip(
                  label: 'Peak Speed',
                  value: Formatters.formatSpeed(session.peakSpeedBytesPerSec),
                ),
                _MetricChip(
                  label: 'Remaining Data',
                  value: Formatters.formatBytes(
                    (session.totalBytes - session.bytesTransferred).clamp(
                      0,
                      session.totalBytes,
                    ),
                  ),
                ),
                _MetricChip(
                  label: 'ETA',
                  value: Formatters.formatDuration(session.estimatedRemaining),
                ),
                _MetricChip(
                  label: 'Completed',
                  value: '${session.completedFiles}/${session.totalFiles}',
                ),
                if (session.failedFiles > 0)
                  _MetricChip(
                    label: 'Failed',
                    value: '${session.failedFiles}',
                    isError: true,
                  ),
              ],
            ),
            if (current != null) ...[
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 12),
              Text(
                'Current file: ${current.name}',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  minHeight: 5,
                  value: current.progressFraction,
                  backgroundColor: AppColors.border,
                  color: AppColors.emerald,
                ),
              ),
            ],
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (isOutgoing &&
                    session.status == TransferSessionStatus.transferring)
                  OutlinedButton.icon(
                    onPressed: () => manager.pauseTransfer(session.transferId),
                    icon: const Icon(Icons.pause_rounded, size: 18),
                    label: const Text('Pause'),
                  ),
                if (isOutgoing &&
                    session.status == TransferSessionStatus.paused)
                  FilledButton.icon(
                    onPressed: () => manager.resumeTransfer(session.transferId),
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Resume'),
                  ),
                OutlinedButton.icon(
                  onPressed: () => manager.cancelTransfer(session.transferId),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Cancel Transfer'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CompletionSummarySection extends ConsumerWidget {
  const _CompletionSummarySection({required this.session});

  final TransferSessionState session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final isSuccess = session.status == TransferSessionStatus.completed;
    final isPartial =
        session.status == TransferSessionStatus.partiallyCompleted;
    final isOutgoing = session.direction == TransferDirection.outgoing;

    final (icon, color, bg, heading) = switch (session.status) {
      TransferSessionStatus.completed => (
        Icons.check_circle_rounded,
        AppColors.success,
        AppColors.successSoft,
        isOutgoing ? 'Files Sent Successfully' : 'Files Received Successfully',
      ),
      TransferSessionStatus.partiallyCompleted => (
        Icons.warning_amber_rounded,
        AppColors.warning,
        AppColors.warningSoft,
        'Transfer Partially Completed',
      ),
      TransferSessionStatus.cancelled => (
        Icons.cancel_outlined,
        AppColors.textSecondary,
        AppColors.surfaceSubtle,
        'Transfer Cancelled',
      ),
      TransferSessionStatus.declined => (
        Icons.block_rounded,
        AppColors.error,
        AppColors.errorSoft,
        'Transfer Declined',
      ),
      _ => (
        Icons.error_outline_rounded,
        AppColors.error,
        AppColors.errorSoft,
        'Transfer Failed',
      ),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: color, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(heading, style: textTheme.titleLarge),
                      const SizedBox(height: 2),
                      Text(
                        '${isOutgoing ? "Recipient" : "Sender"}: ${session.peerDeviceName} (${session.peerPlatform.displayName})',
                        style: textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (session.errorMessage != null && !isSuccess) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  session.errorMessage!,
                  style: textTheme.bodySmall?.copyWith(color: color),
                ),
              ),
            ],
            const SizedBox(height: 18),
            const Divider(),
            const SizedBox(height: 14),
            _SummaryRow(
              label: 'Files Transferred',
              value: '${session.completedFiles} of ${session.totalFiles}',
            ),
            const SizedBox(height: 8),
            _SummaryRow(
              label: 'Total Size',
              value: Formatters.formatBytes(session.bytesTransferred),
            ),
            if (session.averageSpeedBytesPerSec > 0) ...[
              const SizedBox(height: 8),
              _SummaryRow(
                label: 'Average Speed',
                value: Formatters.formatSpeed(session.averageSpeedBytesPerSec),
              ),
            ],
            if (session.peakSpeedBytesPerSec > 0) ...[
              const SizedBox(height: 8),
              _SummaryRow(
                label: 'Peak Speed',
                value: Formatters.formatSpeed(session.peakSpeedBytesPerSec),
              ),
            ],
            if (session.completedAt != null) ...[
              const SizedBox(height: 8),
              _SummaryRow(
                label: 'Completed At',
                value: Formatters.formatTimestamp(session.completedAt!),
              ),
            ],
            if (session.destinationLabel != null) ...[
              const SizedBox(height: 8),
              _SummaryRow(
                label: 'Destination',
                value: session.destinationLabel!,
              ),
            ],
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (!isOutgoing && (isSuccess || isPartial))
                  FilledButton.icon(
                    onPressed: () async {
                      final opened = await ref
                          .read(fileSystemAdapterProvider)
                          .openDestinationLocation();
                      if (!opened && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Saved to: ${session.destinationLabel ?? "destination folder"}',
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.folder_open_rounded, size: 18),
                    label: const Text('Open Received Folder'),
                  ),
                if (isOutgoing &&
                    (isPartial ||
                        session.status == TransferSessionStatus.failed))
                  FilledButton.icon(
                    onPressed: () => ref
                        .read(transferManagerProvider)
                        .resumeTransfer(session.transferId),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Retry Failed Files'),
                  ),
                OutlinedButton(
                  onPressed: () =>
                      Navigator.of(context).popUntil((route) => route.isFirst),
                  child: const Text('Return to Home'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TransferFileRow extends StatelessWidget {
  const _TransferFileRow({required this.file});

  final TransferFileState file;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final (statusColor, statusIcon) = switch (file.status) {
      TransferFileStatus.completed => (
        AppColors.success,
        Icons.check_circle_outline,
      ),
      TransferFileStatus.failed => (AppColors.error, Icons.error_outline),
      TransferFileStatus.cancelled => (
        AppColors.textSecondary,
        Icons.cancel_outlined,
      ),
      TransferFileStatus.verifying => (
        AppColors.primary,
        Icons.verified_user_outlined,
      ),
      TransferFileStatus.transferring => (
        AppColors.primary,
        Icons.sync_rounded,
      ),
      _ => (AppColors.textSecondary, Icons.schedule_rounded),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Icon(
            Formatters.iconForFileName(file.name),
            size: 20,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.relativePath,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  file.errorMessage != null
                      ? file.errorMessage!
                      : '${Formatters.formatBytes(file.bytesTransferred)} / ${Formatters.formatBytes(file.totalBytes)} • ${file.status.label}',
                  style: textTheme.bodySmall?.copyWith(
                    color: file.errorMessage != null
                        ? AppColors.error
                        : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Icon(statusIcon, size: 19, color: statusColor),
        ],
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.label,
    required this.value,
    this.isError = false,
  });

  final String label;
  final String value;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: textTheme.bodySmall),
        Text(
          value,
          style: textTheme.titleSmall?.copyWith(
            color: isError ? AppColors.error : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Text(label, style: textTheme.bodyMedium),
        const SizedBox(width: 12),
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
