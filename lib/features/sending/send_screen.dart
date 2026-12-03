import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/app/theme/app_colors.dart';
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
    final browserClients =
        ref.watch(browserSharingStateProvider).asData?.value.clients ??
        const <BrowserClientConnection>[];
    final isWindows = ref.watch(platformInfoProvider).isWindows;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 860;
        final horizontalPadding = isWide ? 32.0 : 18.0;

        final selectionPane = _SelectionPane(
          mode: _mode,
          onModeChanged: (next) => setState(() => _mode = next),
          textController: _textController,
          textFromClipboard: _textFromClipboard,
          onTextEdited: () => setState(() => _textFromClipboard = false),
          onPasteClipboard: _pasteFromClipboard,
          selection: selection,
          isWindows: isWindows,
          isDragging: _isDragging,
          onDragChanged: (dragging) => setState(() => _isDragging = dragging),
          onDroppedPaths: (paths) =>
              ref.read(sendSelectionProvider.notifier).addDroppedPaths(paths),
        );

        final hasPayload = _mode == _SendMode.files
            ? selection.sources.isNotEmpty
            : _textController.text.trim().isNotEmpty;

        final recipientPane = _RecipientsPane(
          mode: _mode,
          connectionAsync: connectionAsync,
          browserClients: _mode == _SendMode.files
              ? browserClients
              : const <BrowserClientConnection>[],
          hasSelection: hasPayload,
          isStarting: _startingTransfer,
          onSendToPeer: _sendToPeer,
          onSendToBrowser: _sendToBrowserClient,
          onToggleFavorite: (id) =>
              ref.read(connectionManagerProvider).toggleFavorite(id),
        );

        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPadding,
            vertical: 24,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1060),
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 6, child: selectionPane),
                        const SizedBox(width: 24),
                        Expanded(flex: 5, child: recipientPane),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        selectionPane,
                        const SizedBox(height: 28),
                        recipientPane,
                      ],
                    ),
            ),
          ),
        );
      },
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
    final textTheme = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context);

    final modeSelector = SegmentedButton<_SendMode>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(
          value: _SendMode.files,
          label: Text(l10n.sendFilesAction),
          icon: const Icon(Icons.folder_copy_outlined, size: 17),
        ),
        ButtonSegment(
          value: _SendMode.text,
          label: Text(l10n.sendTextAction),
          icon: const Icon(Icons.text_fields_rounded, size: 17),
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
          SectionHeader(
            title: l10n.isHindi
                ? '1. टेक्स्ट या लिंक लिखें'
                : '1. Enter Text or Link',
            subtitle: l10n.isHindi
                ? 'नोट्स, लिंक या क्लिपबोर्ड टेक्स्ट लोकल नेटवर्क पर भेजें।'
                : 'Share notes, links, or clipboard text offline with explicit approval.',
          ),
          const SizedBox(height: 12),
          modeSelector,
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: textController,
                  maxLines: 6,
                  maxLength: SafeTextShareInspector.maxTextLength,
                  onChanged: (_) => onTextEdited(),
                  decoration: const InputDecoration(
                    labelText: 'Message, URL, or note',
                    hintText: 'Type or paste text/links here...',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: onPasteClipboard,
                      icon: const Icon(Icons.content_paste_rounded, size: 17),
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
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.softMint,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Offline URL preview (${preview.scheme}): ${preview.displayHost}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.deepForest,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                if (textFromClipboard) ...[
                  const SizedBox(height: 8),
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

    final pickerControls = Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        FilledButton.icon(
          onPressed: selection.isPicking ? null : notifier.pickFiles,
          icon: const Icon(Icons.insert_drive_file_outlined, size: 18),
          label: const Text('Files'),
        ),
        OutlinedButton.icon(
          onPressed: selection.isPicking ? null : notifier.pickMedia,
          icon: const Icon(Icons.photo_library_outlined, size: 18),
          label: const Text('Photos & Videos'),
        ),
        OutlinedButton.icon(
          onPressed: selection.isPicking ? null : notifier.pickFolder,
          icon: const Icon(Icons.folder_outlined, size: 18),
          label: const Text('Folder'),
        ),
      ],
    );

    Widget dropZoneBody = Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDragging ? AppColors.softMint : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDragging ? AppColors.primary : AppColors.border,
          width: isDragging ? 1.8 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          pickerControls,
          if (isWindows) ...[
            const SizedBox(height: 12),
            Text(
              'Tip: You can also drag and drop files or folders directly from File Explorer.',
              style: textTheme.bodySmall,
            ),
          ],
          if (selection.errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              selection.errorMessage!,
              style: textTheme.bodySmall?.copyWith(color: AppColors.error),
            ),
          ],
          if (selection.skippedCount > 0) ...[
            const SizedBox(height: 10),
            Text(
              '${selection.skippedCount} unreadable item(s) or symlinks were skipped.',
              style: textTheme.bodySmall?.copyWith(color: AppColors.warning),
            ),
          ],
          if (selection.isPicking) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
          ],
          if (!selection.isEmpty) ...[
            const SizedBox(height: 18),
            const Divider(),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${selection.totalFiles} file(s)'
                    '${selection.directoryPaths.isNotEmpty ? " in ${selection.directoryPaths.length} folder(s)" : ""}'
                    ' • ${Formatters.formatBytes(selection.totalBytes)}',
                    style: textTheme.titleSmall,
                  ),
                ),
                TextButton(
                  onPressed: notifier.clear,
                  child: const Text('Clear'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 340),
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
      dropZoneBody = DropTarget(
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
        child: dropZoneBody,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(
          title: '1. Select Items to Send',
          subtitle: 'Pick any files, photos, videos, or folders.',
        ),
        const SizedBox(height: 12),
        modeSelector,
        const SizedBox(height: 14),
        dropZoneBody,
      ],
    );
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
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          _FilePreviewThumb(source: source),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  source.relativePath,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.textPrimary,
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
            onPressed: onRemove,
            icon: const Icon(Icons.close_rounded, size: 18),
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
          image: ResizeImage(FileImage(File(src.localPath)), width: 80),
          width: 40,
          height: 40,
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
                width: 40,
                height: 40,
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
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.softMint,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        Formatters.iconForFileName(source.name),
        color: AppColors.primary,
        size: 20,
      ),
    );
  }
}

class _RecipientsPane extends ConsumerWidget {
  const _RecipientsPane({
    required this.mode,
    required this.connectionAsync,
    required this.browserClients,
    required this.hasSelection,
    required this.isStarting,
    required this.onSendToPeer,
    required this.onSendToBrowser,
    required this.onToggleFavorite,
  });

  final _SendMode mode;
  final AsyncValue<ConnectionManagerState> connectionAsync;
  final List<BrowserClientConnection> browserClients;
  final bool hasSelection;
  final bool isStarting;
  final ValueChanged<PeerConnectionRecord> onSendToPeer;
  final ValueChanged<BrowserClientConnection> onSendToBrowser;
  final ValueChanged<String> onToggleFavorite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: '2. Choose Recipient',
          subtitle: 'Tap Send on any nearby peer or connected browser.',
          trailing: Wrap(
            spacing: 4,
            children: [
              IconButton(
                tooltip: 'Browser Share',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Browser Sharing')),
                        body: const BrowserSharingScreen(),
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.language_rounded, size: 20),
              ),
              IconButton(
                tooltip: 'Scan again',
                onPressed: () => ref
                    .read(localSessionProvider.notifier)
                    .refreshNetworkAndAnnounce(),
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (browserClients.isNotEmpty) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: browserClients.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (context, index) {
                final client = browserClients[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.softMint,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          DevicePlatform.web.icon,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              client.clientName,
                              style: textTheme.titleSmall,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                const StatusPill(
                                  label: 'Web',
                                  tone: StatusTone.active,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    client.remoteIp,
                                    style: textTheme.bodySmall,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton(
                        onPressed: (!hasSelection || isStarting)
                            ? null
                            : () => onSendToBrowser(client),
                        child: const Text('Send'),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
        connectionAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) => Text('Error loading devices: $error'),
          data: (state) {
            final candidates = state.peers
                .where(
                  (p) => p.isNearby || p.status == ConnectionStatus.connected,
                )
                .toList(growable: false);

            if (candidates.isEmpty && browserClients.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.radar_rounded,
                      size: 32,
                      color: AppColors.primary,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'No nearby devices detected',
                      style: textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Keep SimpleShare open on the receiving device, start Browser Sharing for Chrome/Edge, or connect via QR or Manual IP.',
                      style: textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        FilledButton.icon(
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
                          icon: const Icon(Icons.language_rounded, size: 17),
                          label: const Text('Browser Share'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => Scaffold(
                                  appBar: AppBar(
                                    title: const Text('QR Pairing'),
                                  ),
                                  body: const QrPairingScreen(),
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.qr_code_2_rounded, size: 17),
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
                          icon: const Icon(Icons.dialpad_rounded, size: 17),
                          label: const Text('Manual IP'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }

            if (candidates.isEmpty) {
              return const SizedBox.shrink();
            }

            return Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: candidates.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (context, index) {
                  final peer = candidates[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.softMint,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            peer.platform.icon,
                            color: AppColors.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  if (peer.isFavorite) ...[
                                    const Icon(
                                      Icons.star_rounded,
                                      size: 16,
                                      color: AppColors.warning,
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
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  ConnectionStatusBadge(status: peer.status),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      peer.lastUsedAt != null
                                          ? '${peer.ipAddress} • Recent'
                                          : peer.ipAddress,
                                      style: textTheme.bodySmall,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: peer.isFavorite
                              ? 'Unfavorite'
                              : 'Add to favorites',
                          onPressed: () => onToggleFavorite(peer.deviceId),
                          icon: Icon(
                            peer.isFavorite
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 20,
                            color: peer.isFavorite
                                ? AppColors.warning
                                : AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        FilledButton(
                          onPressed: (!hasSelection || isStarting)
                              ? null
                              : () => onSendToPeer(peer),
                          child: Text(
                            mode == _SendMode.text ? 'Send Text' : 'Send',
                          ),
                        ),
                      ],
                    ),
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
