import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/core/transfer/transfer_progress.dart';
import 'package:simpleshare/features/history/domain/transfer_history_entry.dart';
import 'package:simpleshare/features/history/presentation/transfer_history_provider.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';
import 'package:simpleshare/shared/utils/formatters.dart';
import 'package:simpleshare/shared/widgets/section_header.dart';
import 'package:simpleshare/shared/widgets/status_pill.dart';

enum _DirectionFilter { all, sent, received }

enum _StatusFilter { all, completed, failed, cancelled }

class TransferHistoryScreen extends ConsumerStatefulWidget {
  const TransferHistoryScreen({super.key});

  @override
  ConsumerState<TransferHistoryScreen> createState() =>
      _TransferHistoryScreenState();
}

class _TransferHistoryScreenState extends ConsumerState<TransferHistoryScreen> {
  final _searchController = TextEditingController();
  _DirectionFilter _directionFilter = _DirectionFilter.all;
  _StatusFilter _statusFilter = _StatusFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<TransferHistoryEntry> _applyFilters(List<TransferHistoryEntry> entries) {
    final query = _searchController.text.trim().toLowerCase();
    return entries
        .where((entry) {
          if (_directionFilter == _DirectionFilter.sent &&
              entry.direction != TransferDirection.outgoing) {
            return false;
          }
          if (_directionFilter == _DirectionFilter.received &&
              entry.direction != TransferDirection.incoming) {
            return false;
          }

          if (_statusFilter == _StatusFilter.completed &&
              entry.status != TransferSessionStatus.completed) {
            return false;
          }
          if (_statusFilter == _StatusFilter.failed &&
              entry.status != TransferSessionStatus.failed &&
              entry.status != TransferSessionStatus.partiallyCompleted &&
              entry.status != TransferSessionStatus.declined) {
            return false;
          }
          if (_statusFilter == _StatusFilter.cancelled &&
              entry.status != TransferSessionStatus.cancelled) {
            return false;
          }

          if (query.isNotEmpty) {
            final peerMatch = entry.peerDeviceName.toLowerCase().contains(
              query,
            );
            final fileMatch = entry.fileNames.any(
              (name) => name.toLowerCase().contains(query),
            );
            return peerMatch || fileMatch;
          }
          return true;
        })
        .toList(growable: false);
  }

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Transfer History'),
        content: const Text(
          'Remove all saved transfer history records from this device? Received files will not be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(transferHistoryProvider.notifier).clearHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(transferHistoryProvider);
    final filtered = _applyFilters(entries);
    final textTheme = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: 'Transfer History',
                subtitle: 'Local record of sent and received transfers.',
                trailing: entries.isEmpty
                    ? null
                    : OutlinedButton.icon(
                        onPressed: _confirmClear,
                        icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                        label: const Text('Clear'),
                      ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search by device or filename...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: _directionFilter == _DirectionFilter.all,
                    onSelected: (_) =>
                        setState(() => _directionFilter = _DirectionFilter.all),
                  ),
                  ChoiceChip(
                    label: const Text('Sent'),
                    selected: _directionFilter == _DirectionFilter.sent,
                    onSelected: (_) => setState(
                      () => _directionFilter = _DirectionFilter.sent,
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('Received'),
                    selected: _directionFilter == _DirectionFilter.received,
                    onSelected: (_) => setState(
                      () => _directionFilter = _DirectionFilter.received,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Any Status'),
                    selected: _statusFilter == _StatusFilter.all,
                    onSelected: (_) =>
                        setState(() => _statusFilter = _StatusFilter.all),
                  ),
                  ChoiceChip(
                    label: const Text('Completed'),
                    selected: _statusFilter == _StatusFilter.completed,
                    onSelected: (_) =>
                        setState(() => _statusFilter = _StatusFilter.completed),
                  ),
                  ChoiceChip(
                    label: const Text('Failed'),
                    selected: _statusFilter == _StatusFilter.failed,
                    onSelected: (_) =>
                        setState(() => _statusFilter = _StatusFilter.failed),
                  ),
                  ChoiceChip(
                    label: const Text('Cancelled'),
                    selected: _statusFilter == _StatusFilter.cancelled,
                    onSelected: (_) =>
                        setState(() => _statusFilter = _StatusFilter.cancelled),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.history_rounded,
                        size: 38,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        entries.isEmpty
                            ? 'No transfers recorded yet'
                            : 'No matching transfers',
                        style: textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        entries.isEmpty
                            ? 'Completed, failed, and cancelled transfers will appear here.'
                            : 'Try clearing your search or status filters.',
                        style: textTheme.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                )
              else
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (context, index) {
                      final entry = filtered[index];
                      return _HistoryRow(entry: entry);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry});

  final TransferHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final isOutgoing = entry.direction == TransferDirection.outgoing;
    final tone = switch (entry.status) {
      TransferSessionStatus.completed => StatusTone.active,
      TransferSessionStatus.partiallyCompleted => StatusTone.warning,
      TransferSessionStatus.cancelled => StatusTone.neutral,
      _ => StatusTone.error,
    };

    final fileSummary = entry.fileNames.isEmpty
        ? '${entry.fileCount} item(s)'
        : entry.fileCount == 1
        ? entry.fileNames.first
        : '${entry.fileNames.first} + ${entry.fileCount - 1} more';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.softMint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isOutgoing
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              color: AppColors.primary,
              size: 19,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      entry.peerPlatform.icon,
                      size: 15,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${isOutgoing ? "Sent to" : "Received from"} ${entry.peerDeviceName}',
                        style: textTheme.titleSmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(label: entry.status.label, tone: tone),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '$fileSummary • ${Formatters.formatBytes(entry.totalBytes)} • ${Formatters.formatTimestamp(entry.completedAt)}',
                  style: textTheme.bodySmall,
                ),
                if (entry.failureReason != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    entry.failureReason!,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
