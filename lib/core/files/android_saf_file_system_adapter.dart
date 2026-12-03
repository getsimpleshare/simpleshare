import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/files/file_destination.dart';
import 'package:simpleshare/core/files/file_manifest.dart';
import 'package:simpleshare/core/files/file_source.dart';
import 'package:simpleshare/core/files/file_system_adapter.dart';
import 'package:simpleshare/core/utils/uuid_generator.dart';

/// Android [FileSystemAdapter] backed by Storage Access Framework (SAF)
/// through `SafFileBridge` (`com.simpleshare/file_platform`).
class AndroidSafFileSystemAdapter implements FileSystemAdapter {
  AndroidSafFileSystemAdapter({
    required SharedPreferences preferences,
    MethodChannel? channel,
    UuidGenerator? uuidGenerator,
  }) : _preferences = preferences,
       _channel = channel ?? const MethodChannel(channelName),
       _uuidGenerator = uuidGenerator ?? UuidGenerator();

  static const String channelName = 'com.simpleshare/file_platform';
  static const String _destTreeUriKey =
      'simpleshare.android_destination_tree_uri';
  static const String _destNameKey = 'simpleshare.android_destination_name';

  final SharedPreferences _preferences;
  final MethodChannel _channel;
  final UuidGenerator _uuidGenerator;

  String? get _savedTreeUri => _preferences.getString(_destTreeUriKey);

  @override
  Future<PickSelectionResult> pickFiles() => _pickDocuments(mediaOnly: false);

  @override
  Future<PickSelectionResult> pickMedia() => _pickDocuments(mediaOnly: true);

  Future<PickSelectionResult> _pickDocuments({required bool mediaOnly}) async {
    final method = mediaOnly ? 'pickMedia' : 'pickFiles';
    final rawList = await _channel.invokeMethod<List<dynamic>>(
      method,
      <String, dynamic>{'allowMultiple': true},
    );
    if (rawList == null) {
      return const PickSelectionResult(cancelled: true);
    }

    final sources = <FileSource>[];
    var skipped = 0;
    for (final item in rawList) {
      if (item is! Map) {
        skipped++;
        continue;
      }
      final uri = item['uri'] as String?;
      final name = item['name'] as String?;
      final size = (item['size'] as num?)?.toInt() ?? 0;
      final mimeType = item['mimeType'] as String?;
      final modMs = (item['lastModified'] as num?)?.toInt();

      if (uri == null || name == null) {
        skipped++;
        continue;
      }
      final safeName = TransferPathValidator.sanitizeSegment(name);
      sources.add(
        AndroidSafFileSource(
          fileId: _uuidGenerator.generateV4(),
          uri: uri,
          name: safeName,
          relativePath: safeName,
          size: size,
          mimeType: mimeType,
          lastModified: modMs != null
              ? DateTime.fromMillisecondsSinceEpoch(modMs, isUtc: true)
              : null,
          channel: _channel,
        ),
      );
    }

    return PickSelectionResult(
      sources: List<FileSource>.unmodifiable(sources),
      skippedCount: skipped,
    );
  }

  @override
  Future<PickSelectionResult> pickFolder() async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'pickFolder',
    );
    if (result == null) {
      return const PickSelectionResult(cancelled: true);
    }

    final rawEntries = result['entries'] as List<dynamic>? ?? const <dynamic>[];
    final skippedCount = (result['skippedCount'] as num?)?.toInt() ?? 0;
    final sources = <FileSource>[];
    final directories = <String>[];

    for (final item in rawEntries) {
      if (item is! Map) continue;
      final type = item['type'] as String?;
      final relPath = item['relativePath'] as String?;
      if (relPath == null ||
          !TransferPathValidator.isSafeRelativePath(relPath)) {
        continue;
      }
      final safeRel = TransferPathValidator.validateAndNormalize(relPath);
      if (type == 'directory') {
        directories.add(safeRel);
      } else if (type == 'file') {
        final uri = item['uri'] as String?;
        final name = item['name'] as String?;
        final size = (item['size'] as num?)?.toInt() ?? 0;
        final mimeType = item['mimeType'] as String?;
        final modMs = (item['lastModified'] as num?)?.toInt();
        if (uri == null || name == null) continue;
        sources.add(
          AndroidSafFileSource(
            fileId: _uuidGenerator.generateV4(),
            uri: uri,
            name: TransferPathValidator.sanitizeSegment(name),
            relativePath: safeRel,
            size: size,
            mimeType: mimeType,
            lastModified: modMs != null
                ? DateTime.fromMillisecondsSinceEpoch(modMs, isUtc: true)
                : null,
            channel: _channel,
          ),
        );
      }
    }

    return PickSelectionResult(
      sources: List<FileSource>.unmodifiable(sources),
      directoryPaths: List<String>.unmodifiable(directories),
      skippedCount: skippedCount,
    );
  }

  @override
  Future<List<FileSource>> resolveDroppedPaths(List<String> paths) async {
    return const <FileSource>[];
  }

  @override
  Future<String?> pickDestinationDirectory() async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'pickDestinationFolder',
    );
    if (result == null) return null;
    final uri = result['uri'] as String?;
    final name = result['name'] as String? ?? 'Selected Folder';
    if (uri == null || uri.isEmpty) return null;

    await _preferences.setString(_destTreeUriKey, uri);
    await _preferences.setString(_destNameKey, name);
    return name;
  }

  @override
  Future<String> getDestinationDisplayName() async {
    final treeUri = _savedTreeUri;
    if (treeUri == null || treeUri.isEmpty) {
      return 'Not selected (choose folder)';
    }
    final liveName = await _channel.invokeMethod<String>(
      'getTreeDisplayName',
      <String, dynamic>{'treeUri': treeUri},
    );
    return liveName ??
        (_preferences.getString(_destNameKey) ?? 'Selected Folder');
  }

  @override
  Future<bool> hasValidDestination() async {
    final treeUri = _savedTreeUri;
    if (treeUri == null || treeUri.isEmpty) return false;
    final ok = await _channel.invokeMethod<bool>(
      'canAccessTreeUri',
      <String, dynamic>{'treeUri': treeUri},
    );
    return ok ?? false;
  }

  @override
  Future<void> ensureDirectory(String relativePath) async {
    final treeUri = _savedTreeUri;
    if (treeUri == null || treeUri.isEmpty) {
      throw StateError('No Android destination folder selected.');
    }
    await _channel.invokeMethod<bool>('createDirectory', <String, dynamic>{
      'treeUri': treeUri,
      'relativePath': TransferPathValidator.validateAndNormalize(relativePath),
    });
  }

  @override
  Future<bool> hasConflict(String relativePath) async {
    final treeUri = _savedTreeUri;
    if (treeUri == null || treeUri.isEmpty) return false;
    final exists = await _channel
        .invokeMethod<bool>('checkConflict', <String, dynamic>{
          'treeUri': treeUri,
          'relativePath': TransferPathValidator.validateAndNormalize(
            relativePath,
          ),
        });
    return exists ?? false;
  }

  @override
  Future<FileDestination> createDestination({
    required String relativePath,
    String mimeType = 'application/octet-stream',
  }) async {
    final treeUri = _savedTreeUri;
    if (treeUri == null || treeUri.isEmpty) {
      throw StateError('Select a destination folder before receiving files.');
    }
    return AndroidSafFileDestination(
      treeUri: treeUri,
      relativePath: TransferPathValidator.validateAndNormalize(relativePath),
      mimeType: mimeType,
      channel: _channel,
    );
  }

  @override
  Future<bool> openDestinationLocation() async {
    final treeUri = _savedTreeUri;
    if (treeUri == null || treeUri.isEmpty) return false;
    final opened = await _channel.invokeMethod<bool>(
      'openFolder',
      <String, dynamic>{'treeUri': treeUri},
    );
    return opened ?? false;
  }
}
