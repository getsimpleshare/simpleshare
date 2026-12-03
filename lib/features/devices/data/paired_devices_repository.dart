import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/features/devices/domain/paired_device.dart';

/// Persists paired SimpleShare device metadata locally without storing
/// ephemeral pairing tokens.
class PairedDevicesRepository {
  PairedDevicesRepository({required SharedPreferences preferences})
    : _preferences = preferences;

  static const String _storageKey = 'simpleshare.paired_devices';

  final SharedPreferences _preferences;

  List<PairedDevice> loadAll() {
    final raw = _preferences.getString(_storageKey);
    if (raw == null || raw.isEmpty) {
      return const <PairedDevice>[];
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <PairedDevice>[];

      final items = <PairedDevice>[];
      for (final element in decoded) {
        if (element is Map<String, dynamic>) {
          final parsed = PairedDevice.fromJson(element);
          if (parsed != null) items.add(parsed);
        }
      }
      items.sort((a, b) => b.lastConnectedAt.compareTo(a.lastConnectedAt));
      return List<PairedDevice>.unmodifiable(items);
    } catch (_) {
      return const <PairedDevice>[];
    }
  }

  Future<List<PairedDevice>> saveDevice(PairedDevice device) async {
    final current = loadAll()
        .where((d) => d.deviceId != device.deviceId)
        .toList();
    current.insert(0, device);
    await _persist(current);
    return List<PairedDevice>.unmodifiable(current);
  }

  Future<List<PairedDevice>> removeDevice(String deviceId) async {
    final updated = loadAll().where((d) => d.deviceId != deviceId).toList();
    await _persist(updated);
    return List<PairedDevice>.unmodifiable(updated);
  }

  Future<List<PairedDevice>> clearRecentUsage() async {
    final updated = loadAll()
        .map((d) => d.copyWith(lastUsedAt: () => null))
        .toList(growable: false);
    await _persist(updated);
    return List<PairedDevice>.unmodifiable(updated);
  }

  Future<void> _persist(List<PairedDevice> devices) async {
    final encoded = jsonEncode(devices.map((d) => d.toJson()).toList());
    await _preferences.setString(_storageKey, encoded);
  }
}
