import 'dart:collection';

/// Immutable snapshot of transfer speed and remaining-time telemetry.
class TransferSpeedMetrics {
  const TransferSpeedMetrics({
    this.currentBytesPerSec = 0,
    this.averageBytesPerSec = 0,
    this.peakBytesPerSec = 0,
    this.estimatedRemaining,
  });

  final double currentBytesPerSec;
  final double averageBytesPerSec;
  final double peakBytesPerSec;
  final Duration? estimatedRemaining;
}

class _SpeedSample {
  const _SpeedSample(this.timestampMs, this.totalBytes);
  final int timestampMs;
  final int totalBytes;
}

/// Computes truthful, jitter-smoothed transfer speed metrics using actual
/// confirmed byte counts over a sliding window (`~1.5s`) combined with session
/// average speed and peak tracking.
class SpeedTracker {
  SpeedTracker({
    required int startedAtMs,
    this.windowMs = 1500,
    this.minEtaElapsedMs = 1000,
    this.minEtaBytes = 131072, // 128 KiB
  }) : _startedAtMs = startedAtMs {
    _samples.add(_SpeedSample(startedAtMs, 0));
  }

  final int _startedAtMs;
  final int windowMs;
  final int minEtaElapsedMs;
  final int minEtaBytes;

  final Queue<_SpeedSample> _samples = Queue<_SpeedSample>();
  double _emaCurrent = 0;
  double _peak = 0;

  TransferSpeedMetrics record({
    required int nowMs,
    required int bytesTransferred,
    required int totalBytes,
  }) {
    final safeNow = nowMs < _startedAtMs ? _startedAtMs : nowMs;
    if (_samples.isEmpty ||
        safeNow - _samples.last.timestampMs >= 50 ||
        bytesTransferred != _samples.last.totalBytes) {
      _samples.add(_SpeedSample(safeNow, bytesTransferred));
    }

    final cutoff = safeNow - windowMs;
    while (_samples.length > 2 && _samples.first.timestampMs < cutoff) {
      _samples.removeFirst();
    }

    final elapsedMs = safeNow - _startedAtMs;
    final average = elapsedMs >= 200 && bytesTransferred > 0
        ? bytesTransferred / (elapsedMs / 1000.0)
        : 0.0;

    var current = average;
    if (_samples.length >= 2) {
      final oldest = _samples.first;
      final newest = _samples.last;
      final dtMs = newest.timestampMs - oldest.timestampMs;
      final dBytes = newest.totalBytes - oldest.totalBytes;
      if (dtMs >= 150 && dBytes >= 0) {
        final instant = dBytes / (dtMs / 1000.0);
        _emaCurrent = _emaCurrent == 0
            ? instant
            : (_emaCurrent * 0.6) + (instant * 0.4);
        current = _emaCurrent;
      }
    }

    if (elapsedMs >= 300 && current > _peak) {
      _peak = current;
    }

    final remainingBytes = totalBytes - bytesTransferred;
    final hasEnoughDataForEta =
        elapsedMs >= minEtaElapsedMs &&
        (bytesTransferred >= minEtaBytes ||
            (totalBytes > 0 && bytesTransferred / totalBytes >= 0.02));

    Duration? eta;
    if (remainingBytes <= 0 && totalBytes > 0) {
      eta = Duration.zero;
    } else if (hasEnoughDataForEta && remainingBytes > 0) {
      // Blend current rolling speed and overall average for stable ETA.
      final effectiveSpeed = current > 0 && average > 0
          ? (current * 0.65) + (average * 0.35)
          : (current > 0 ? current : average);
      if (effectiveSpeed > 0) {
        eta = Duration(seconds: (remainingBytes / effectiveSpeed).round());
      }
    }

    return TransferSpeedMetrics(
      currentBytesPerSec: current,
      averageBytesPerSec: average,
      peakBytesPerSec: _peak,
      estimatedRemaining: eta,
    );
  }
}
