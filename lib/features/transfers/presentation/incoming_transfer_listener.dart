import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/core/files/file_destination.dart';
import 'package:simpleshare/core/transfer/transfer_progress.dart';
import 'package:simpleshare/features/connections/presentation/connection_provider.dart';
import 'package:simpleshare/features/transfers/presentation/active_transfer_screen.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';
import 'package:simpleshare/shared/utils/formatters.dart';

/// Listens globally for incoming transfer offers and prompts the receiver
/// for explicit approval using an adaptive bottom sheet (mobile) or dialog (desktop).
class IncomingTransferListener extends ConsumerStatefulWidget {
  const IncomingTransferListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<IncomingTransferListener> createState() =>
      _IncomingTransferListenerState();
}

class _IncomingTransferListenerState
    extends ConsumerState<IncomingTransferListener> {
  final Set<String> _presentedOfferIds = <String>{};

  @override
  Widget build(BuildContext context) {
    ref.listen(transferManagerStateProvider, (previous, next) {
      final offers =
          next.asData?.value.pendingOffers ?? const <IncomingTransferOffer>[];
      for (final offer in offers) {
        if (_presentedOfferIds.add(offer.transferId)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _presentOffer(offer);
          });
        }
      }
    });

    return widget.child;
  }

  Future<void> _presentOffer(IncomingTransferOffer offer) async {
    // Explicit trusted-device fast-accept applies ONLY if the user specifically
    // opted in AND disabled extra confirmation on that paired device.
    final pairedPeer = ref
        .read(connectionStateProvider)
        .asData
        ?.value
        .findById(offer.senderDeviceId);
    if (pairedPeer != null &&
        pairedPeer.isPaired &&
        pairedPeer.fastAcceptEnabled &&
        !pairedPeer.requireConfirmation &&
        offer.hasDestinationPermission &&
        !offer.hasConflicts) {
      final result = await ref
          .read(transferManagerProvider)
          .acceptIncomingTransfer(offer.transferId);
      if (result.statusCode >= 200 && result.statusCode < 300) {
        _presentedOfferIds.remove(offer.transferId);
        return;
      }
    }

    if (!mounted) return;
    final isDesktop = MediaQuery.sizeOf(context).width >= 760;

    try {
      if (isDesktop) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Incoming Transfer Request'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: _IncomingOfferBody(
                offer: offer,
                onAccepted: (transferId, conflictPolicy) =>
                    _handleAccepted(dialogContext, transferId, conflictPolicy),
                onDeclined: (transferId) =>
                    _handleDeclined(dialogContext, transferId),
              ),
            ),
          ),
        );
      } else {
        await showModalBottomSheet<void>(
          context: context,
          isDismissible: false,
          enableDrag: false,
          isScrollControlled: true,
          builder: (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Incoming Transfer Request',
                    style: Theme.of(sheetContext).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 14),
                  _IncomingOfferBody(
                    offer: offer,
                    onAccepted: (transferId, conflictPolicy) => _handleAccepted(
                      sheetContext,
                      transferId,
                      conflictPolicy,
                    ),
                    onDeclined: (transferId) =>
                        _handleDeclined(sheetContext, transferId),
                  ),
                ],
              ),
            ),
          ),
        );
      }
    } finally {
      _presentedOfferIds.remove(offer.transferId);
    }
  }

  Future<void> _handleAccepted(
    BuildContext modalContext,
    String transferId,
    FileConflictPolicy conflictPolicy,
  ) async {
    final result = await ref
        .read(transferManagerProvider)
        .acceptIncomingTransfer(transferId, conflictPolicy: conflictPolicy);
    if (!modalContext.mounted) return;
    if (result.statusCode >= 200 && result.statusCode < 300) {
      Navigator.of(modalContext).pop();
      if (mounted) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ActiveTransferScreen(transferId: transferId),
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(modalContext).showSnackBar(
        SnackBar(
          content: Text(
            result.body['error'] as String? ?? 'Could not accept transfer.',
          ),
        ),
      );
    }
  }

  Future<void> _handleDeclined(
    BuildContext modalContext,
    String transferId,
  ) async {
    await ref.read(transferManagerProvider).declineIncomingTransfer(transferId);
    if (modalContext.mounted) {
      Navigator.of(modalContext).pop();
    }
  }
}

class _IncomingOfferBody extends ConsumerStatefulWidget {
  const _IncomingOfferBody({
    required this.offer,
    required this.onAccepted,
    required this.onDeclined,
  });

  final IncomingTransferOffer offer;
  final Future<void> Function(
    String transferId,
    FileConflictPolicy conflictPolicy,
  )
  onAccepted;
  final Future<void> Function(String transferId) onDeclined;

  @override
  ConsumerState<_IncomingOfferBody> createState() => _IncomingOfferBodyState();
}

class _IncomingOfferBodyState extends ConsumerState<_IncomingOfferBody> {
  late String _destLabel;
  late bool _hasPermission;
  bool _submitting = false;
  FileConflictPolicy _conflictPolicy = FileConflictPolicy.rename;

  @override
  void initState() {
    super.initState();
    _destLabel = widget.offer.destinationLabel;
    _hasPermission = widget.offer.hasDestinationPermission;
  }

  Future<void> _chooseDestination() async {
    final adapter = ref.read(fileSystemAdapterProvider);
    final chosen = await adapter.pickDestinationDirectory();
    if (chosen == null) return;
    final valid = await adapter.hasValidDestination();
    ref.invalidate(destinationInfoProvider);
    if (mounted) {
      setState(() {
        _destLabel = chosen;
        _hasPermission = valid;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final offer = widget.offer;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.softMint,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  offer.senderPlatform.icon,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(offer.senderDeviceName, style: textTheme.titleSmall),
                    Text(
                      '${offer.senderPlatform.displayName} • ${offer.fileCount} file(s) • ${Formatters.formatBytes(offer.totalBytes)}',
                      style: textTheme.bodySmall,
                    ),
                    if (offer.directoryPaths.isNotEmpty)
                      Text(
                        'Includes ${offer.directoryPaths.length} folder(s)',
                        style: textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 160),
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: offer.files.length,
            separatorBuilder: (_, _) => const Divider(),
            itemBuilder: (context, index) {
              final f = offer.files[index];
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      Formatters.iconForFileName(f.name),
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        f.relativePath,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      Formatters.formatBytes(f.totalBytes),
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _hasPermission
                ? AppColors.background
                : AppColors.warningSoft,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Icon(
                _hasPermission
                    ? Icons.folder_outlined
                    : Icons.folder_off_outlined,
                size: 18,
                color: _hasPermission ? AppColors.primary : AppColors.warning,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Save to', style: textTheme.bodySmall),
                    Text(
                      _destLabel,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _submitting ? null : _chooseDestination,
                child: Text(_hasPermission ? 'Change' : 'Choose'),
              ),
            ],
          ),
        ),
        if (offer.hasConflicts) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.warningSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${offer.conflictingPaths.length} file(s) already exist in the destination folder.',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<FileConflictPolicy>(
                  initialValue: _conflictPolicy,
                  decoration: const InputDecoration(
                    labelText: 'If file already exists',
                    isDense: true,
                  ),
                  items: [
                    for (final p in FileConflictPolicy.values)
                      DropdownMenuItem(value: p, child: Text(p.label)),
                  ],
                  onChanged: _submitting
                      ? null
                      : (v) {
                          if (v != null) {
                            setState(() => _conflictPolicy = v);
                          }
                        },
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _submitting
                    ? null
                    : () async {
                        setState(() => _submitting = true);
                        await widget.onDeclined(offer.transferId);
                      },
                child: const Text('Decline'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _submitting || !_hasPermission
                    ? null
                    : () async {
                        setState(() => _submitting = true);
                        await widget.onAccepted(
                          offer.transferId,
                          _conflictPolicy,
                        );
                        if (mounted) setState(() => _submitting = false);
                      },
                child: const Text('Accept'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
