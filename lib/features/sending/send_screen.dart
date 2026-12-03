import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
import 'package:simpleshare/app/theme/app_spacing.dart';
import 'package:simpleshare/core/files/file_source.dart';
import 'package:simpleshare/features/browser_sharing/domain/browser_session.dart';
import 'package:simpleshare/features/browser_sharing/presentation/browser_sharing_screen.dart';
import 'package:simpleshare/features/connections/domain/connection_record.dart';
import 'package:simpleshare/features/connections/presentation/connection_provider.dart';
import 'package:simpleshare/features/connections/presentation/manual_connection_screen.dart';
import 'package:simpleshare/features/pairing/domain/pairing_models.dart';
import 'package:simpleshare/features/pairing/presentation/qr_pairing_screen.dart';
import 'package:simpleshare/features/sending/presentation/send_selection_provider.dart';
import 'package:simpleshare/features/text_sharing/domain/text_share_models.dart';
import 'package:simpleshare/features/transfers/presentation/active_transfer_screen.dart';
import 'package:simpleshare/l10n/app_localizations.dart';
import 'package:simpleshare/shared/extensions/device_platform_ui.dart';
import 'package:simpleshare/shared/models/device_platform.dart';
import 'package:simpleshare/shared/utils/formatters.dart';
import 'package:simpleshare/shared/utils/session_status_ui.dart';
import 'package:simpleshare/shared/widgets/app_surface.dart';
import 'package:simpleshare/shared/widgets/connection_status_badge.dart';
import 'package:simpleshare/shared/widgets/section_header.dart';
import 'package:simpleshare/shared/widgets/status_pill.dart';

class SendScreen extends ConsumerStatefulWidget {
  const SendScreen({super.key});

  @override
  ConsumerState<SendScreen> createState() => _SendScreenState();
}

enum _SendMode { files, text }

class _SendScreenState extends ConsumerState<SendScreen> {
  bool _isDragging = false;
  bool _startingTransfer = false;
  _SendMode _mode = _SendMode.files;
  final TextEditingController _textController = TextEditingController();
  bool _textFromClipboard = false;
  String? _selectedPeerId;
  String? _selectedBrowserClientId;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final pasted = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (pasted.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Clipboard has no text to paste.')),
      );
      return;
    }
    setState(() {
      _textController.text = pasted;
      _textFromClipboard = true;
    });
  }

  Future<void> _sendToPeer(PeerConnectionRecord peer) async {
    if (_mode == _SendMode.text) {
      await _sendTextToPeer(peer);
      return;
    }
    final selection = ref.read(sendSelectionProvider);
    if (selection.sources.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select at least one file or folder first.'),
        ),
      );
      return;
    }
    if (_startingTransfer) return;
    setState(() => _startingTransfer = true);

    try {
      await ref.read(connectionManagerProvider).markDeviceUsed(peer.deviceId);
      final transferId = await ref
          .read(transferManagerProvider)
          .startOutgoingTransfer(
            peerDeviceId: peer.deviceId,
            peerDeviceName: peer.displayLabel,
            peerPlatform: peer.platform,
            peerIp: peer.ipAddress,
            peerPort: peer.httpPort,
            sources: selection.sources,
            directoryPaths: selection.directoryPaths,
            skippedCount: selection.skippedCount,
          );

      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ActiveTransferScreen(transferId: transferId),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not start transfer: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _startingTransfer = false);
    }
  }

  Future<void> _sendTextToPeer(PeerConnectionRecord peer) async {
    final content = _textController.text.trim();
    if (content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter or paste text/link first.')),
      );
      return;
    }
    if (_startingTransfer) return;
    setState(() => _startingTransfer = true);

    try {
      await ref.read(connectionManagerProvider).markDeviceUsed(peer.deviceId);
      final result = await ref
          .read(textShareManagerProvider)
          .sendTextOffer(
            peerDeviceName: peer.displayLabel,
            peerPlatform: peer.platform,
            peerIp: peer.ipAddress,
            peerPort: peer.httpPort,
            content: content,
            fromClipboard: _textFromClipboard,
          );
      if (!mounted) return;
      final label = switch (result.status) {
        TextShareStatus.accepted => 'Text delivered to ${peer.displayLabel}.',
        TextShareStatus.declined => '${peer.displayLabel} declined the text.',
        _ => result.errorMessage ?? 'Text delivery failed.',
      };
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(label)));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not send text: $error')));
      }
    } finally {
      if (mounted) setState(() => _startingTransfer = false);
    }
  }

  Future<void> _sendToBrowserClient(BrowserClientConnection client) async {
    final selection = ref.read(sendSelectionProvider);
    if (selection.sources.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select at least one file or folder first.'),
        ),
      );
      return;
    }
    if (_startingTransfer) return;
    setState(() => _startingTransfer = true);

    try {
      final transferId = await ref
          .read(transferManagerProvider)
          .startOutgoingBrowserTransfer(
            browserClientId: client.clientId,
            browserClientName: client.clientName,
            sources: selection.sources,
            directoryPaths: selection.directoryPaths,
            skippedCount: selection.skippedCount,
          );

      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ActiveTransferScreen(transferId: transferId),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not start browser transfer: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _startingTransfer = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selection = ref.watch(sendSelectionProvider);
    final connectionAsync = ref.watch(connectionStateProvider);
    final session = ref.watch(localSessionProvider);
    final browserClients =
        ref.watch(browserSharingStateProvider).asData?.value.clients ??
        const <BrowserClientConnection>[];
    final isWindows = ref.watch(platformInfoProvider).isWindows;

    final peers =
        connectionAsync.asData?.value.peers
            .where((p) => p.isNearby || p.status == ConnectionStatus.connected)
            .toList(growable: false) ??
        const <PeerConnectionRecord>[];
    final activeBrowsers = _mode == _SendMode.files
        ? browserClients
        : const <BrowserClientConnection>[];

    PeerConnectionRecord? selectedPeer;
    if (_selectedPeerId != null) {
      for (final p in peers) {
        if (p.deviceId == _selectedPeerId) {
          selectedPeer = p;
          break;
        }
      }
    }
    BrowserClientConnection? selectedBrowser;
    if (_selectedBrowserClientId != null) {
      for (final c in activeBrowsers) {
        if (c.clientId == _selectedBrowserClientId) {
          selectedBrowser = c;
          break;
        }
      }
    }

    final hasPayload = _mode == _SendMode.files
        ? selection.sources.isNotEmpty
        : _textController.text.trim().isNotEmpty;
    final hasRecipient = selectedPeer != null || selectedBrowser != null;

    final String summaryCount = _mode == _SendMode.files
        ? '${selection.totalFiles} ${selection.totalFiles == 1 ? "item" : "items"}'
        : '1 text snippet';
    final String? recipientName =
        selectedPeer?.displayLabel ?? selectedBrowser?.clientName;

    VoidCallback? primarySendCallback;
    if (hasPayload && hasRecipient && !_startingTransfer) {
      if (selectedPeer != null) {
        final target = selectedPeer;
        primarySendCallback = () => _sendToPeer(target);
      } else if (selectedBrowser != null) {
        final target = selectedBrowser;
        primarySendCallback = () => _sendToBrowserClient(target);
      }
    }

    return Column(
      children: [
        Expanded(
          child: AppPageScrollView(
            maxWidth: AppSpacing.maxSendWidth,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 780;

                final selectionPane = _SelectionPane(
                  mode: _mode,
                  onModeChanged: (next) => setState(() {
                    _mode = next;
                    if (next == _SendMode.text) {
                      _selectedBrowserClientId = null;
                    }
                  }),
                  textController: _textController,
                  textFromClipboard: _textFromClipboard,
                  onTextEdited: () =>
                      setState(() => _textFromClipboard = false),
                  onPasteClipboard: _pasteFromClipboard,
                  selection: selection,
                  isWindows: isWindows,
                  isDragging: _isDragging,
                  onDragChanged: (dragging) =>
                      setState(() => _isDragging = dragging),
                  onDroppedPaths: (paths) => ref
                      .read(sendSelectionProvider.notifier)
                      .addDroppedPaths(paths),
                );

                final recipientPane = _RecipientsPane(
                  mode: _mode,
                  session: session,
                  connectionAsync: connectionAsync,
                  browserClients: activeBrowsers,
                  selectedPeerId: selectedPeer?.deviceId,
                  selectedBrowserClientId: selectedBrowser?.clientId,
                  onSelectPeer: (peer) => setState(() {
                    _selectedPeerId = peer.deviceId;
                    _selectedBrowserClientId = null;
                  }),
                  onSelectBrowser: (client) => setState(() {
                    _selectedBrowserClientId = client.clientId;
                    _selectedPeerId = null;
                  }),
                  onToggleFavorite: (id) =>
                      ref.read(connectionManagerProvider).toggleFavorite(id),
                );

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 6, child: selectionPane),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(flex: 5, child: recipientPane),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    selectionPane,
                    const SizedBox(height: AppSpacing.lg),
                    recipientPane,
                  ],
                );
              },
            ),
          ),
        ),
        _PrimarySendBar(
          hasPayload: hasPayload,
          hasRecipient: hasRecipient,
          isStarting: _startingTransfer,
          summaryCount: summaryCount,
          totalBytesLabel: _mode == _SendMode.files && !selection.isEmpty
              ? Formatters.formatBytes(selection.totalBytes)
              : null,
          recipientName: recipientName,
          onSend: primarySendCallback,
        ),
      ],
    );
  }
}

class _PrimarySendBar extends StatelessWidget {
  const _PrimarySendBar({
    required this.hasPayload,
    required this.hasRecipient,
    required this.isStarting,
    required this.summaryCount,
    required this.totalBytesLabel,
    required this.recipientName,
    required this.onSend,
  });

  final bool hasPayload;
  final bool hasRecipient;
  final bool isStarting;
  final String summaryCount;
  final String? totalBytesLabel;
  final String? recipientName;
  final VoidCallback? onSend;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final statusText = !hasPayload
        ? 'Select files, a folder, or text to share'
        : !hasRecipient
        ? '$summaryCount selected${totalBytesLabel != null ? " ($totalBytesLabel)" : ""} • Choose a recipient'
        : '$summaryCount${totalBytesLabel != null ? " ($totalBytesLabel)" : ""} → $recipientName';

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSpacing.maxSendWidth),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      statusText,
                      style: textTheme.bodySmall?.copyWith(
                        color: hasPayload && hasRecipient
                            ? palette.textPrimary
                            : palette.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Receiver must approve before transfer starts',
                      style: textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: onSend,
                icon: isStarting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 17),
                label: Text(hasRecipient ? 'Send ($summaryCount)' : 'Send'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectionPane extends ConsumerWidget {
  const _SelectionPane({
    required this.mode,
    required this.onModeChanged,
    required this.textController,
    required this.textFromClipboard,
    required this.onTextEdited,
    required this.onPasteClipboard,
    required this.selection,
    required this.isWindows,
    required this.isDragging,
    required this.onDragChanged,
    required this.onDroppedPaths,
  });

  final _SendMode mode;
  final ValueChanged<_SendMode> onModeChanged;
  final TextEditingController textController;
  final bool textFromClipboard;
  final VoidCallback onTextEdited;
  final VoidCallback onPasteClipboard;
  final SendSelectionState selection;
  final bool isWindows;
  final bool isDragging;
  final ValueChanged<bool> onDragChanged;
  final ValueChanged<List<String>> onDroppedPaths;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(sendSelectionProvider.notifier);
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context);

    final header = const SectionHeader(
      title: '1. Select what to share',
      subtitle: 'Choose files, photos, videos, folders or text.',
    );

    final modeSelector = SegmentedButton<_SendMode>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(
          value: _SendMode.files,
          label: Text('Files'),
          icon: Icon(Icons.folder_copy_outlined, size: 16),
        ),
        ButtonSegment(
          value: _SendMode.text,
          label: Text('Text / Link'),
          icon: Icon(Icons.text_fields_rounded, size: 16),
        ),
      ],
      selected: <_SendMode>{mode},
      onSelectionChanged: (v) => onModeChanged(v.first),
    );

    if (mode == _SendMode.text) {
      final preview = SafeTextShareInspector.tryExtractSafeUrlPreview(
        textController.text,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const SizedBox(height: AppSpacing.sm),
          Align(alignment: Alignment.centerLeft, child: modeSelector),
          const SizedBox(height: AppSpacing.sm),
          AppSurface(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: textController,
                  maxLines: 5,
                  maxLength: SafeTextShareInspector.maxTextLength,
                  onChanged: (_) => onTextEdited(),
                  decoration: const InputDecoration(
                    labelText: 'Message, URL, or note',
                    hintText: 'Type or paste text/links here...',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: onPasteClipboard,
                      icon: const Icon(Icons.content_paste_rounded, size: 16),
                      label: Text(l10n.pasteFromClipboard),
                    ),
                    if (textController.text.isNotEmpty)
                      TextButton(
                        onPressed: () {
                          textController.clear();
                          onTextEdited();
                        },
                        child: const Text('Clear'),
                      ),
                  ],
                ),
                if (preview != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: palette.softMint,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Offline URL preview (${preview.scheme}): ${preview.displayHost}',
                      style: textTheme.bodySmall?.copyWith(
                        color: palette.deepForest,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                if (textFromClipboard) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Prepared from explicit clipboard paste (not monitored automatically).',
                    style: textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    final folderSummaries = _summarizeFolders(selection);

    Widget filesSurface = AppSurface(
      color: isDragging ? palette.softMint : palette.surface,
      borderColor: isDragging ? palette.primary : palette.border,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: selection.isPicking ? null : notifier.pickFiles,
                icon: const Icon(Icons.insert_drive_file_outlined, size: 16),
                label: const Text('Browse Files'),
              ),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: palette.softMint,
                  foregroundColor: palette.deepForest,
                ),
                onPressed: selection.isPicking ? null : notifier.pickMedia,
                icon: const Icon(Icons.photo_library_outlined, size: 16),
                label: const Text('Photos & Videos'),
              ),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: palette.surfaceSubtle,
                  foregroundColor: palette.textPrimary,
                ),
                onPressed: selection.isPicking ? null : notifier.pickFolder,
                icon: const Icon(Icons.folder_outlined, size: 16),
                label: const Text('Select Folder'),
              ),
            ],
          ),
          if (isWindows) ...[
            const SizedBox(height: 8),
            Text(
              'Drag and drop files or folders here from File Explorer.',
              style: textTheme.bodySmall,
            ),
          ],
          if (selection.errorMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              selection.errorMessage!,
              style: textTheme.bodySmall?.copyWith(color: palette.error),
            ),
          ],
          if (selection.skippedCount > 0) ...[
            const SizedBox(height: 6),
            Text(
              '${selection.skippedCount} unreadable item(s) or symlinks were skipped.',
              style: textTheme.bodySmall?.copyWith(color: palette.warning),
            ),
          ],
          if (selection.isPicking) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
          if (!selection.isEmpty) ...[
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${selection.totalFiles} ${selection.totalFiles == 1 ? "item" : "items"} • ${Formatters.formatBytes(selection.totalBytes)}',
                    style: textTheme.titleSmall,
                  ),
                ),
                TextButton(
                  onPressed: notifier.clear,
                  child: const Text('Clear all'),
                ),
              ],
            ),
            if (folderSummaries.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final folder in folderSummaries)
                    Chip(
                      avatar: Icon(
                        Icons.folder_rounded,
                        size: 15,
                        color: palette.primary,
                      ),
                      label: Text('${folder.name} (${folder.count} files)'),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: selection.sources.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (context, index) {
                  final source = selection.sources[index];
                  return _SelectedFileRow(
                    source: source,
                    onRemove: () => notifier.removeSource(source.fileId),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );

    if (isWindows) {
      filesSurface = DropTarget(
        onDragEntered: (_) => onDragChanged(true),
        onDragExited: (_) => onDragChanged(false),
        onDragDone: (details) {
          onDragChanged(false);
          final paths = details.files
              .map((item) => item.path)
              .where((path) => path.isNotEmpty)
              .toList(growable: false);
          onDroppedPaths(paths);
        },
        child: filesSurface,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: AppSpacing.sm),
        Align(alignment: Alignment.centerLeft, child: modeSelector),
        const SizedBox(height: AppSpacing.sm),
        filesSurface,
      ],
    );
  }

  List<({String name, int count})> _summarizeFolders(
    SendSelectionState selection,
  ) {
    if (selection.directoryPaths.isEmpty) return const [];
    final counts = <String, int>{};
    for (final src in selection.sources) {
      final parts = src.relativePath.split('/');
      if (parts.length > 1) {
        counts[parts.first] = (counts[parts.first] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) {
      return [
        for (final dir in selection.directoryPaths)
          (name: dir.split('/').first, count: 0),
      ];
    }
    return [
      for (final entry in counts.entries) (name: entry.key, count: entry.value),
    ];
  }
}

class _SelectedFileRow extends StatelessWidget {
  const _SelectedFileRow({required this.source, required this.onRemove});

  final FileSource source;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          _FilePreviewThumb(source: source),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  source.relativePath,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.of(context).textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  Formatters.formatBytes(source.size),
                  style: textTheme.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove item',
            visualDensity: VisualDensity.compact,
            onPressed: onRemove,
            icon: const Icon(Icons.close_rounded, size: 17),
          ),
        ],
      ),
    );
  }
}

class _FilePreviewThumb extends StatelessWidget {
  const _FilePreviewThumb({required this.source});

  final FileSource source;

  @override
  Widget build(BuildContext context) {
    final src = source;
    if (src is LocalFileSource && src.isMedia && _isImageFile(src.name)) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image(
          image: ResizeImage(FileImage(File(src.localPath)), width: 72),
          width: 34,
          height: 34,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _fallbackIcon(),
        ),
      );
    }

    if (src is AndroidSafFileSource && src.isMedia) {
      return FutureBuilder<Uint8List?>(
        future: src.loadThumbnail(maxSize: 96),
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          if (bytes != null && bytes.isNotEmpty) {
            return ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                bytes,
                width: 34,
                height: 34,
                fit: BoxFit.cover,
              ),
            );
          }
          return _fallbackIcon();
        },
      );
    }

    return _fallbackIcon();
  }

  bool _isImageFile(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif');
  }

  Widget _fallbackIcon() {
    return AppIconBadge(
      icon: Formatters.iconForFileName(source.name),
      size: 34,
      iconSize: 17,
    );
  }
}

class _RecipientsPane extends ConsumerWidget {
  const _RecipientsPane({
    required this.mode,
    required this.session,
    required this.connectionAsync,
    required this.browserClients,
    required this.selectedPeerId,
    required this.selectedBrowserClientId,
    required this.onSelectPeer,
    required this.onSelectBrowser,
    required this.onToggleFavorite,
  });

  final _SendMode mode;
  final LocalSessionState session;
  final AsyncValue<ConnectionManagerState> connectionAsync;
  final List<BrowserClientConnection> browserClients;
  final String? selectedPeerId;
  final String? selectedBrowserClientId;
  final ValueChanged<PeerConnectionRecord> onSelectPeer;
  final ValueChanged<BrowserClientConnection> onSelectBrowser;
  final ValueChanged<String> onToggleFavorite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final (lanLabel, lanTone) = SessionStatusUi.summarizeLan(session);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: '2. Choose recipient',
          subtitle: 'Select a nearby peer or browser session',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StatusPill(label: lanLabel, tone: lanTone),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Refresh devices',
                visualDensity: VisualDensity.compact,
                onPressed: () => ref
                    .read(localSessionProvider.notifier)
                    .refreshNetworkAndAnnounce(),
                icon: const Icon(Icons.refresh_rounded, size: 19),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (browserClients.isNotEmpty) ...[
          AppSurface(
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: browserClients.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (context, index) {
                final client = browserClients[index];
                final selected = client.clientId == selectedBrowserClientId;
                return ListTile(
                  selected: selected,
                  selectedTileColor: palette.softMint,
                  leading: AppIconBadge(
                    icon: DevicePlatform.web.icon,
                    size: 36,
                    iconSize: 18,
                  ),
                  title: Text(client.clientName, style: textTheme.titleSmall),
                  subtitle: Text(
                    'Browser • ${client.remoteIp}',
                    style: textTheme.bodySmall,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const StatusPill(label: 'Web', tone: StatusTone.active),
                      const SizedBox(width: 8),
                      Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: selected
                            ? palette.primary
                            : palette.textSecondary,
                        size: 20,
                      ),
                    ],
                  ),
                  onTap: () => onSelectBrowser(client),
                );
              },
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        connectionAsync.when(
          loading: () => const AppSurface(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
          error: (error, _) => AppSurface(
            padding: const EdgeInsets.all(14),
            child: Text('Error loading devices: $error'),
          ),
          data: (state) {
            final candidates = state.peers
                .where(
                  (p) => p.isNearby || p.status == ConnectionStatus.connected,
                )
                .toList(growable: false);

            if (candidates.isEmpty && browserClients.isEmpty) {
              return AppEmptyState(
                icon: Icons.radar_rounded,
                title: 'No recipient detected yet',
                subtitle: mode == _SendMode.text
                    ? 'Open SimpleShare on the target device, or connect via QR or Manual IP.'
                    : 'Open SimpleShare on another device or pick a connection method below.',
                actions: [
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(
                              title: const Text('Browser Sharing'),
                            ),
                            body: const BrowserSharingScreen(),
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.language_rounded, size: 16),
                    label: const Text('Browser Share'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(title: const Text('QR Pairing')),
                            body: const QrPairingScreen(),
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                    label: const Text('QR Pair'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ManualConnectionScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.dialpad_rounded, size: 16),
                    label: const Text('Manual IP'),
                  ),
                ],
              );
            }

            if (candidates.isEmpty) {
              return const SizedBox.shrink();
            }

            return AppSurface(
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: candidates.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (context, index) {
                  final peer = candidates[index];
                  final selected = peer.deviceId == selectedPeerId;
                  return ListTile(
                    selected: selected,
                    selectedTileColor: palette.softMint,
                    leading: AppIconBadge(
                      icon: peer.platform.icon,
                      size: 36,
                      iconSize: 18,
                    ),
                    title: Row(
                      children: [
                        if (peer.isFavorite) ...[
                          Icon(
                            Icons.star_rounded,
                            size: 15,
                            color: palette.warning,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Flexible(
                          child: Text(
                            peer.displayLabel,
                            style: textTheme.titleSmall,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    subtitle: Row(
                      children: [
                        ConnectionStatusBadge(status: peer.status),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '${peer.platform.displayName} • ${peer.ipAddress}',
                            style: textTheme.bodySmall,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: peer.isFavorite
                              ? 'Unfavorite'
                              : 'Add to favorites',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => onToggleFavorite(peer.deviceId),
                          icon: Icon(
                            peer.isFavorite
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 18,
                            color: peer.isFavorite
                                ? palette.warning
                                : palette.textSecondary,
                          ),
                        ),
                        Icon(
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          color: selected
                              ? palette.primary
                              : palette.textSecondary,
                          size: 20,
                        ),
                      ],
                    ),
                    onTap: () => onSelectPeer(peer),
                  );
                },
              ),
            );
          },
        ),
      ],
    );
  }
}
