import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/features/connections/presentation/connection_provider.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';

/// Listens globally for incoming connection requests and presents an adaptive
/// approval dialog (desktop) or modal bottom sheet (mobile).
class IncomingRequestListener extends ConsumerStatefulWidget {
  const IncomingRequestListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<IncomingRequestListener> createState() =>
      _IncomingRequestListenerState();
}

class _IncomingRequestListenerState
    extends ConsumerState<IncomingRequestListener> {
  final Set<String> _activeDialogIds = <String>{};

  @override
  Widget build(BuildContext context) {
    ref.listen(connectionStateProvider, (previous, next) {
      final requests =
          next.asData?.value.incomingRequests ??
          const <IncomingConnectionRequest>[];
      if (requests.isEmpty) return;

      for (final request in requests) {
        if (_activeDialogIds.add(request.handshakeId)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _presentRequestPrompt(request);
          });
        }
      }
    });

    return widget.child;
  }

  Future<void> _presentRequestPrompt(IncomingConnectionRequest request) async {
    final isDesktop = MediaQuery.sizeOf(context).width >= 760;

    try {
      if (isDesktop) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => _DesktopIncomingDialog(
            request: request,
            onAccept: () {
              ref
                  .read(connectionManagerProvider)
                  .acceptIncomingRequest(request.handshakeId);
              Navigator.of(dialogContext).pop();
            },
            onDecline: () {
              ref
                  .read(connectionManagerProvider)
                  .declineIncomingRequest(request.handshakeId);
              Navigator.of(dialogContext).pop();
            },
          ),
        );
      } else {
        await showModalBottomSheet<void>(
          context: context,
          isDismissible: false,
          enableDrag: false,
          builder: (sheetContext) => _MobileIncomingSheet(
            request: request,
            onAccept: () {
              ref
                  .read(connectionManagerProvider)
                  .acceptIncomingRequest(request.handshakeId);
              Navigator.of(sheetContext).pop();
            },
            onDecline: () {
              ref
                  .read(connectionManagerProvider)
                  .declineIncomingRequest(request.handshakeId);
              Navigator.of(sheetContext).pop();
            },
          ),
        );
      }
    } finally {
      _activeDialogIds.remove(request.handshakeId);
    }
  }
}

class _DesktopIncomingDialog extends StatelessWidget {
  const _DesktopIncomingDialog({
    required this.request,
    required this.onAccept,
    required this.onDecline,
  });

  final IncomingConnectionRequest request;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AlertDialog(
      title: const Text('Incoming Connection Request'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: _RequestSummaryBody(request: request, textTheme: textTheme),
      ),
      actions: [
        OutlinedButton(onPressed: onDecline, child: const Text('Decline')),
        FilledButton(onPressed: onAccept, child: const Text('Accept')),
      ],
    );
  }
}

class _MobileIncomingSheet extends StatelessWidget {
  const _MobileIncomingSheet({
    required this.request,
    required this.onAccept,
    required this.onDecline,
  });

  final IncomingConnectionRequest request;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Incoming Connection Request', style: textTheme.titleLarge),
            const SizedBox(height: 14),
            _RequestSummaryBody(request: request, textTheme: textTheme),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onDecline,
                    child: const Text('Decline'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: onAccept,
                    child: const Text('Accept'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestSummaryBody extends StatelessWidget {
  const _RequestSummaryBody({required this.request, required this.textTheme});

  final IncomingConnectionRequest request;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surfaceSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: palette.softMint,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(request.platform.icon, color: palette.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(request.deviceName, style: textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  '${request.platform.displayName} • ${request.connectionMethod.label}',
                  style: textTheme.bodySmall,
                ),
                Text(
                  '${request.remoteIp}:${request.httpPort}',
                  style: textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
