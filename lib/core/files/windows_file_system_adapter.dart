import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/files/file_destination.dart';
import 'package:simpleshare/core/files/file_manifest.dart';
import 'package:simpleshare/core/files/file_source.dart';
import 'package:simpleshare/core/files/file_system_adapter.dart';
import 'package:simpleshare/core/utils/app_logger.dart';
import 'package:simpleshare/core/utils/uuid_generator.dart';

/// Windows / desktop [FileSystemAdapter] using standard `dart:io` streaming
/// and native dialogs via `file_picker`.
class WindowsFileSystemAdapter implements FileSystemAdapter {
  WindowsFileSystemAdapter({
    required SharedPreferences preferences,
    UuidGenerator? uuidGenerator,
    String? overrideRootDirectory,
  }) : _preferences = preferences,
       _uuidGenerator = uuidGenerator ?? UuidGenerator(),
       _overrideRootDirectory = overrideRootDirectory;

  static const String _destDirKey = 'simpleshare.windows_destination_dir';

  final SharedPreferences _preferences;
  final UuidGenerator _uuidGenerator;
  final String? _overrideRootDirectory;
  final AppLogger _logger = const AppLogger('WindowsFileSystem');

  String _resolveRootDirectoryPath() {
    if (_overrideRootDirectory != null && _overrideRootDirectory.isNotEmpty) {
      return _overrideRootDirectory;
    }
    final saved = _preferences.getString(_destDirKey);
    if (saved != null && saved.trim().isNotEmpty) {
      return saved.trim();
    }
    final userProfile = Platform.environment['USERPROFILE'];
    if (userProfile != null && userProfile.isNotEmpty) {
      return p.join(userProfile, 'Downloads', 'SimpleShare');
    }
    return p.join(Directory.current.path, 'SimpleShareReceived');
  }

  @override
  Future<PickSelectionResult> pickFiles() async {
    final picked = await FilePicker.pickFiles();
    if (picked.isEmpty) {
      return const PickSelectionResult(cancelled: true);
    }
    final paths = picked
        .map((f) => f.path)
        .whereType<String>()
        .toList(growable: false);
    return _collectFromPaths(paths);
  }

  @override
  Future<PickSelectionResult> pickMedia() async {
    final picked = await FilePicker.pickFiles(type: FileType.media);
    if (picked.isEmpty) {
      return const PickSelectionResult(cancelled: true);
    }
    final paths = picked
        .map((f) => f.path)
        .whereType<String>()
        .toList(growable: false);
    return _collectFromPaths(paths);
  }

  @override
  Future<PickSelectionResult> pickFolder() async {
    final selectedUri = await FilePicker.pickDirectory();
    if (selectedUri == null) {
      return const PickSelectionResult(cancelled: true);
    }
    final selectedDir = selectedUri.toFilePath();
    if (selectedDir.trim().isEmpty) {
      return const PickSelectionResult(cancelled: true);
    }
    return _collectFromPaths(<String>[selectedDir]);
  }

  @override
  Future<List<FileSource>> resolveDroppedPaths(List<String> paths) async {
    final result = await _collectFromPaths(paths);
    return result.sources;
  }

  /// Public helper for recursive folder & file collection (also used in tests).
  Future<PickSelectionResult> collectFromPaths(List<String> paths) {
    return _collectFromPaths(paths);
  }

  Future<PickSelectionResult> _collectFromPaths(List<String> paths) async {
    final sources = <FileSource>[];
    final directories = <String>[];
    var skippedCount = 0;

    for (final rawPath in paths) {
      final entityType = await FileSystemEntity.type(
        rawPath,
        followLinks: false,
      );
      if (entityType == FileSystemEntityType.link) {
        // Never follow OS symbolic links into external paths.
        skippedCount++;
        continue;
      }
      if (entityType == FileSystemEntityType.file) {
        try {
          final file = File(rawPath);
          final stat = await file.stat();
          final safeName = TransferPathValidator.sanitizeSegment(
            p.basename(rawPath),
          );
          sources.add(
            LocalFileSource(
              fileId: _uuidGenerator.generateV4(),
              file: file,
              relativePath: safeName,
              size: stat.size,
              lastModified: stat.modified.toUtc(),
            ),
          );
        } catch (error) {
          _logger.warning('Skipping unreadable file $rawPath', error);
          skippedCount++;
        }
      } else if (entityType == FileSystemEntityType.directory) {
        final rootDir = Directory(rawPath);
        final rootName = TransferPathValidator.sanitizeSegment(
          p.basename(rawPath),
        );
        directories.add(rootName);
        skippedCount += await _walkDirectory(
          dir: rootDir,
          relativePrefix: rootName,
          sources: sources,
          directories: directories,
        );
      } else {
        skippedCount++;
      }
    }

    return PickSelectionResult(
      sources: List<FileSource>.unmodifiable(sources),
      directoryPaths: List<String>.unmodifiable(directories),
      skippedCount: skippedCount,
    );
  }

  Future<int> _walkDirectory({
    required Directory dir,
    required String relativePrefix,
    required List<FileSource> sources,
    required List<String> directories,
  }) async {
    var skipped = 0;
    try {
      await for (final entity in dir.list(
        recursive: false,
        followLinks: false,
      )) {
        try {
          if (entity is Link) {
            skipped++;
            continue;
          }
          final name = TransferPathValidator.sanitizeSegment(
            p.basename(entity.path),
          );
          final relPath = '$relativePrefix/$name';

          if (entity is Directory) {
            directories.add(relPath);
            skipped += await _walkDirectory(
              dir: entity,
              relativePrefix: relPath,
              sources: sources,
              directories: directories,
            );
          } else if (entity is File) {
            final stat = await entity.stat();
            sources.add(
              LocalFileSource(
                fileId: _uuidGenerator.generateV4(),
                file: entity,
                relativePath: relPath,
                size: stat.size,
                lastModified: stat.modified.toUtc(),
              ),
            );
          } else {
            skipped++;
          }
        } catch (_) {
          skipped++;
        }
      }
    } catch (error) {
      _logger.warning('Failed to read directory ${dir.path}', error);
      skipped++;
    }
    return skipped;
  }

  @override
  Future<String?> pickDestinationDirectory() async {
    final selectedUri = await FilePicker.pickDirectory();
    if (selectedUri == null) return null;
    final selected = selectedUri.toFilePath().trim();
    if (selected.isEmpty) return null;
    final dir = Directory(selected);
    await dir.create(recursive: true);
    await _preferences.setString(_destDirKey, dir.path);
    return dir.path;
  }

  @override
  Future<String> getDestinationDisplayName() async {
    return _resolveRootDirectoryPath();
  }

  @override
  Future<bool> hasValidDestination() async {
    try {
      final dir = Directory(_resolveRootDirectoryPath());
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return await dir.exists();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> ensureDirectory(String relativePath) async {
    final safePath = TransferPathValidator.resolveSafeLocalPath(
      _resolveRootDirectoryPath(),
      relativePath,
    );
    await Directory(safePath).create(recursive: true);
  }

  @override
  Future<bool> hasConflict(String relativePath) async {
    final safePath = TransferPathValidator.resolveSafeLocalPath(
      _resolveRootDirectoryPath(),
      relativePath,
    );
    return File(safePath).exists();
  }

  @override
  Future<FileDestination> createDestination({
    required String relativePath,
    String mimeType = 'application/octet-stream',
  }) async {
    final root = _resolveRootDirectoryPath();
    await Directory(root).create(recursive: true);
    return LocalFileDestination(
      rootDirectory: root,
      relativePath: TransferPathValidator.validateAndNormalize(relativePath),
    );
  }

  @override
  Future<bool> openDestinationLocation() async {
    final root = _resolveRootDirectoryPath();
    try {
      await Directory(root).create(recursive: true);
      if (Platform.isWindows) {
        await Process.start('explorer.exe', <String>[root]);
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Removes orphaned `.simpleshare.part` staging files older than [maxAge].
  Future<int> cleanupStaleStagingFiles({
    Duration maxAge = const Duration(hours: 6),
  }) async {
    final root = Directory(_resolveRootDirectoryPath());
    if (!await root.exists()) return 0;
    final cutoff = DateTime.now().subtract(maxAge);
    var removed = 0;
    try {
      await for (final entity in root.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is File &&
            entity.path.endsWith(LocalFileDestination.partSuffix)) {
          try {
            final stat = await entity.stat();
            if (stat.modified.isBefore(cutoff)) {
              await entity.delete();
              removed++;
            }
          } catch (_) {}
        }
      }
    } catch (_) {}
    return removed;
  }
}
