import 'dart:async';
import 'dart:math' as math;

/// Runs asynchronous transfer items with bounded, adaptive concurrency so
/// sockets, file descriptors, and memory remain strictly controlled.
class TransferQueue {
  TransferQueue({int maxConcurrency = 4})
    : _configuredMax = maxConcurrency.clamp(1, 8),
      _effectiveMax = maxConcurrency.clamp(1, 8);

  int _configuredMax;
  int _effectiveMax;
  int _pressureEvents = 0;

  int get maxConcurrency => _configuredMax;
  int get effectiveConcurrency => _effectiveMax;

  void updateMaxConcurrency(int value) {
    _configuredMax = value.clamp(1, 8);
    _effectiveMax = math.min(_effectiveMax, _configuredMax);
    if (_pressureEvents == 0) {
      _effectiveMax = _configuredMax;
    }
  }

  /// Reduces active worker target smoothly if repeated I/O or socket pressure
  /// occurs, keeping at least 1 worker active.
  void reportResourcePressure() {
    _pressureEvents++;
    if (_pressureEvents >= 2 && _effectiveMax > 1) {
      _effectiveMax = math.max(1, _effectiveMax ~/ 2);
    }
  }

  void resetPressure() {
    _pressureEvents = 0;
    _effectiveMax = _configuredMax;
  }

  Future<void> runAll<T>({
    required List<T> items,
    required Future<void> Function(T item) task,
    required bool Function() shouldStop,
  }) async {
    if (items.isEmpty) return;

    var nextIndex = 0;
    final workerCount = math.min(items.length, _configuredMax);

    Future<void> worker(int workerSlot) async {
      while (!shouldStop()) {
        // Respect dynamic backoff under resource pressure.
        if (workerSlot >= _effectiveMax) {
          break;
        }
        if (nextIndex >= items.length) break;
        final item = items[nextIndex++];
        await task(item);
      }
    }

    await Future.wait(
      List<Future<void>>.generate(workerCount, (slot) => worker(slot)),
    );
  }
}
