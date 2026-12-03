import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/features/text_sharing/domain/text_share_models.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';

/// Listens globally for incoming text, link, or explicit clipboard share offers
/// and prompts the receiver for approval without ever auto-opening links.
class IncomingTextListener extends ConsumerStatefulWidget {
  const IncomingTextListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<IncomingTextListener> createState() =>
      _IncomingTextListenerState();
}

class _IncomingTextListenerState extends ConsumerState<IncomingTextListener> {
  final Set<String> _presentedIds = <String>{};

  @override
  Widget build(BuildContext context) {
    ref.listen(textShareStateProvider, (_, next) {
      final offers =
          next.asData?.value.pendingOffers ?? const <IncomingTextShareOffer>[];
      for (final offer in offers) {
        if (_presentedIds.add(offer.shareId)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _presentTextOffer(offer);
          });
        }
      }
    });

    return widget.child;
  }

  Future<void> _presentTextOffer(IncomingTextShareOffer offer) async {
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          final urlPreview = offer.urlPreview;
          final textTheme = Theme.of(ctx).textTheme;
          return AlertDialog(
            title: Text(
              offer.fromClipboard
                  ? 'Incoming Clipboard Share'
                  : 'Incoming Text / Link',
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        offer.senderPlatform.icon,
                        color: AppColors.of(ctx).primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'From ${offer.senderDeviceName} • ${offer.kind.label}',
                          style: textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                  if (urlPreview != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.of(ctx).softMint,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.of(ctx).border),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.link_rounded,
                            size: 18,
                            color: AppColors.of(ctx).primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Link target (${urlPreview.scheme}): ${urlPreview.displayHost} — inspect before opening',
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.of(ctx).deepForest,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 200),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.of(ctx).surfaceSubtle,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.of(ctx).border),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        offer.content,
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.of(ctx).textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              OutlinedButton(
                onPressed: () {
                  ref
                      .read(textShareManagerProvider)
                      .declineIncomingText(offer.shareId);
                  Navigator.of(ctx).pop();
                },
                child: const Text('Decline'),
              ),
              FilledButton.icon(
                onPressed: () async {
                  final accepted = ref
                      .read(textShareManagerProvider)
                      .acceptIncomingText(offer.shareId);
                  if (accepted != null) {
                    await Clipboard.setData(
                      ClipboardData(text: accepted.content),
                    );
                  }
                  if (ctx.mounted) {
                    Navigator.of(ctx).pop();
                  }
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Received and copied to clipboard'),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.copy_rounded, size: 17),
                label: const Text('Accept & Copy'),
              ),
            ],
          );
        },
      );
    } finally {
      _presentedIds.remove(offer.shareId);
    }
  }
}
