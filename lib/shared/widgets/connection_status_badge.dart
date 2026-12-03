import 'package:flutter/material.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/shared/widgets/status_pill.dart';

/// Displays a consistent status pill for a peer's [ConnectionStatus].
class ConnectionStatusBadge extends StatelessWidget {
  const ConnectionStatusBadge({super.key, required this.status});

  final ConnectionStatus status;

  @override
  Widget build(BuildContext context) {
    final tone = switch (status) {
      ConnectionStatus.connected => StatusTone.active,
      ConnectionStatus.paired ||
      ConnectionStatus.discovered => StatusTone.neutral,
      ConnectionStatus.connecting ||
      ConnectionStatus.awaitingApproval => StatusTone.warning,
      ConnectionStatus.disconnected => StatusTone.neutral,
      ConnectionStatus.failed => StatusTone.error,
    };

    return StatusPill(label: status.label, tone: tone);
  }
}
