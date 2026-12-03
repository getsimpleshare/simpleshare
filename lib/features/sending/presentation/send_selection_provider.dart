import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simpleshare/app/providers/core_providers.dart';
import 'package:simpleshare/core/files/android_saf_file_system_adapter.dart';
import 'package:simpleshare/core/files/file_manifest.dart';
import 'package:simpleshare/core/files/file_source.dart';
import 'package:simpleshare/core/utils/uuid_generator.dart';

@immutable
class SendSelectionState {
  const SendSelectionState({
    this.sources = const <FileSource>[],
    this.directoryPaths = const <String>[],
    this.skippedCount = 0,
    this.isPicking = false,
    this.errorMessage,
  });

  final List<FileSource> sources;
  final List<String> directoryPaths;
  final int skippedCount;
  final bool isPicking;
  final String? errorMessage;

  int get totalFiles => sources.length;
  int get totalBytes => sources.fold<int>(0, (sum, s) => sum + s.size);
  bool get isEmpty => sources.isEmpty && directoryPaths.isEmpty;

  SendSelectionState copyWith({
    List<FileSource>? sources,
    List<String>? directoryPaths,
    int? skippedCount,
    bool? isPicking,
    String? Function()? errorMessage,
  }) {
    return SendSelectionState(
      sources: sources ?? this.sources,
      directoryPaths: directoryPaths ?? this.directoryPaths,
      skippedCount: skippedCount ?? this.skippedCount,
      isPicking: isPicking ?? this.isPicking,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }
}

class SendSelectionNotifier extends Notifier<SendSelectionState> {
  @override
  SendSelectionState build() => const SendSelectionState();

  Future<void> pickFiles() =>
      _runPick(() => ref.read(fileSystemAdapterProvider).pickFiles());

  Future<void> pickMedia() =>
      _runPick(() => ref.read(fileSystemAdapterProvider).pickMedia());

  Future<void> pickFolder() =>
      _runPick(() => ref.read(fileSystemAdapterProvider).pickFolder());

  Future<void> addDroppedPaths(List<String> paths) async {
    if (paths.isEmpty) return;
    state = state.copyWith(isPicking: true, errorMessage: () => null);
    try {
      final adapter = ref.read(fileSystemAdapterProvider);
      final dropped = await adapter.resolveDroppedPaths(paths);
      _mergeResults(PickSelectionResult(sources: dropped));
    } catch (error) {
      state = state.copyWith(
        isPicking: false,
        errorMessage: () => 'Could not add dropped items: $error',
      );
    }
  }

  void removeSource(String fileId) {
    final updated = state.sources
        .where((s) => s.fileId != fileId)
        .toList(growable: false);
    state = state.copyWith(sources: updated);
  }

  void clear() {
    state = const SendSelectionState();
  }

  /// Imports SAF file metadata entries forwarded from Android `ACTION_SEND`.
  void addAndroidSharedFiles(List<dynamic> rawFiles) {
    if (rawFiles.isEmpty) return;
    final uuid = UuidGenerator();
    const channel = MethodChannel(AndroidSafFileSystemAdapter.channelName);
    final imported = <FileSource>[];
    for (final item in rawFiles) {
      if (item is! Map) continue;
      final uri = item['uri'] as String?;
      final name = item['name'] as String?;
      if (uri == null || name == null) continue;
      final safeName = TransferPathValidator.sanitizeSegment(name);
      imported.add(
        AndroidSafFileSource(
          fileId: uuid.generateV4(),
          uri: uri,
          name: safeName,
          relativePath: safeName,
          size: (item['size'] as num?)?.toInt() ?? 0,
          mimeType: item['mimeType'] as String?,
          channel: channel,
        ),
      );
    }
    if (imported.isNotEmpty) {
      _mergeResults(PickSelectionResult(sources: imported));
    }
  }

  Future<void> _runPick(Future<PickSelectionResult> Function() action) async {
    state = state.copyWith(isPicking: true, errorMessage: () => null);
    try {
      final result = await action();
      if (result.cancelled) {
        state = state.copyWith(isPicking: false);
        return;
      }
      _mergeResults(result);
    } catch (error) {
      state = state.copyWith(
        isPicking: false,
        errorMessage: () => 'Selection failed: $error',
      );
    }
  }

  void _mergeResults(PickSelectionResult result) {
    final existingRelPaths = state.sources.map((s) => s.relativePath).toSet();
    final mergedSources = <FileSource>[...state.sources];
    for (final src in result.sources) {
      if (existingRelPaths.add(src.relativePath)) {
        mergedSources.add(src);
      }
    }

    final mergedDirs = <String>{
      ...state.directoryPaths,
      ...result.directoryPaths,
    }.toList(growable: false);

    state = state.copyWith(
      sources: List<FileSource>.unmodifiable(mergedSources),
      directoryPaths: List<String>.unmodifiable(mergedDirs),
      skippedCount: state.skippedCount + result.skippedCount,
      isPicking: false,
      errorMessage: () => null,
    );
  }
}

final sendSelectionProvider =
    NotifierProvider<SendSelectionNotifier, SendSelectionState>(
      SendSelectionNotifier.new,
    );
