import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/shared/widgets/status_pill.dart';

/// Shared helper deriving honest LAN status labels and tones from [LocalSessionState].
class SessionStatusUi {
  const SessionStatusUi._();

  static (String label, StatusTone tone) summarizeLan(
    LocalSessionState session,
  ) {
    if (session.isStarting) {
      return ('Connecting', StatusTone.neutral);
    }
    if (!session.isHttpRunning) {
      return ('Offline', StatusTone.error);
    }
    if (session.interfaces.isEmpty) {
      return ('Network unavailable', StatusTone.warning);
    }
    if (session.isDiscoveryRunning) {
      return ('Ready', StatusTone.active);
    }
    return ('Connecting', StatusTone.warning);
  }

  static (String label, StatusTone tone) summarizeReceiver({
    required LocalSessionState session,
    required bool receivingEnabled,
  }) {
    if (!receivingEnabled) {
      return ('Receiving paused', StatusTone.warning);
    }
    if (session.isStarting) {
      return ('Starting listener', StatusTone.neutral);
    }
    if (!session.isHttpRunning) {
      return ('Offline', StatusTone.error);
    }
    if (session.interfaces.isEmpty) {
      return ('Network unavailable', StatusTone.warning);
    }
    return ('Ready for transfers', StatusTone.active);
  }
}
