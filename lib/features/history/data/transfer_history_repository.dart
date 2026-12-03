import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/features/history/domain/transfer_history_entry.dart';

/// Persists local transfer history metadata in [SharedPreferences].
class TransferHistoryRepository {
  TransferHistoryRepository({required SharedPreferences preferences})
    : _preferences = preferences;

  static const String _storageKey = 'simpleshare.transfer_history';
  static const int maxEntries = 200;

  final SharedPreferences _preferences;

  List<TransferHistoryEntry> loadAll() {
    final raw = _preferences.getString(_storageKey);
    if (raw == null || raw.isEmpty) {
      return const <TransferHistoryEntry>[];
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <TransferHistoryEntry>[];

      final entries = <TransferHistoryEntry>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final parsed = TransferHistoryEntry.fromJson(item);
          if (parsed != null) entries.add(parsed);
        }
      }
      entries.sort((a, b) => b.completedAt.compareTo(a.completedAt));
      return List<TransferHistoryEntry>.unmodifiable(entries);
    } catch (_) {
      return const <TransferHistoryEntry>[];
    }
  }

  Future<List<TransferHistoryEntry>> addEntry(
    TransferHistoryEntry entry,
  ) async {
    final updated = loadAll()
        .where((e) => e.transferId != entry.transferId)
        .toList(growable: true);
    updated.insert(0, entry);
    if (updated.length > maxEntries) {
      updated.removeRange(maxEntries, updated.length);
    }
    await _persist(updated);
    return List<TransferHistoryEntry>.unmodifiable(updated);
  }

  Future<List<TransferHistoryEntry>> clearAll() async {
    await _preferences.remove(_storageKey);
    return const <TransferHistoryEntry>[];
  }

  Future<void> _persist(List<TransferHistoryEntry> entries) async {
    final encoded = jsonEncode(entries.map((e) => e.toJson()).toList());
    await _preferences.setString(_storageKey, encoded);
  }
}
