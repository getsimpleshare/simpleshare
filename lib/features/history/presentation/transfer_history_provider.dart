import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/features/history/domain/transfer_history_entry.dart';

class TransferHistoryNotifier extends Notifier<List<TransferHistoryEntry>> {
  @override
  List<TransferHistoryEntry> build() {
    ref.watch(transferManagerStateProvider);
    return ref.read(transferHistoryRepositoryProvider).loadAll();
  }

  Future<void> clearHistory() async {
    await ref.read(transferHistoryRepositoryProvider).clearAll();
    state = const <TransferHistoryEntry>[];
  }
}

final transferHistoryProvider =
    NotifierProvider<TransferHistoryNotifier, List<TransferHistoryEntry>>(
      TransferHistoryNotifier.new,
    );
