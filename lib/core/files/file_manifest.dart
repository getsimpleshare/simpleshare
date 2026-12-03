import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// Validates and sanitizes transfer relative paths to prevent path traversal,
/// absolute-path escapes, and invalid OS filename characters.
class TransferPathValidator {
  const TransferPathValidator._();

  static const int maxPathLength = 512;
  static const int maxSegmentLength = 180;

  static final Set<String> _windowsReservedNames = <String>{
    'CON',
    'PRN',
    'AUX',
    'NUL',
    'COM1',
    'COM2',
    'COM3',
    'COM4',
    'COM5',
    'COM6',
    'COM7',
    'COM8',
    'COM9',
    'LPT1',
    'LPT2',
    'LPT3',
    'LPT4',
    'LPT5',
    'LPT6',
    'LPT7',
    'LPT8',
    'LPT9',
  };

  /// Returns `true` when [rawPath] is a safe, relative forward-slash path
  /// with no traversal (`..`), drive letters, or control characters.
  static bool isSafeRelativePath(String rawPath) {
    if (rawPath.isEmpty || rawPath.length > maxPathLength) return false;
    if (rawPath.contains('\x00')) return false;
    if (rawPath.startsWith('/') || rawPath.startsWith('\\')) return false;
    if (RegExp(r'^[a-zA-Z]:').hasMatch(rawPath)) return false;

    final normalized = rawPath.replaceAll('\\', '/');
    final segments = normalized.split('/');
    if (segments.isEmpty) return false;

    for (final segment in segments) {
      if (segment.isEmpty || segment == '.' || segment == '..') {
        return false;
      }
      if (segment.toLowerCase().endsWith('.simpleshare.part')) {
        return false;
      }
      if (segment.length > maxSegmentLength) return false;
      if (_containsControlChars(segment)) return false;
      if (_hasUnsafeCharacters(segment)) return false;
    }
    return true;
  }

  /// Normalizes and validates a relative path, throwing [ArgumentError] if unsafe.
  static String validateAndNormalize(String rawPath) {
    final normalized = rawPath.replaceAll('\\', '/').trim();
    if (!isSafeRelativePath(normalized)) {
      throw ArgumentError.value(
        rawPath,
        'rawPath',
        'Unsafe or invalid relative transfer path.',
      );
    }
    final segments = normalized.split('/').map(sanitizeSegment).toList();
    return segments.join('/');
  }

  /// Sanitizes a single path segment for safe cross-platform storage while
  /// preserving Unicode characters and spaces.
  static String sanitizeSegment(String segment) {
    var cleaned = segment.trim();
    cleaned = cleaned.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_');
    cleaned = cleaned.replaceAll(RegExp(r'\.+$'), '');
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') {
      return 'file';
    }
    final upperStem = p.basenameWithoutExtension(cleaned).toUpperCase();
    if (_windowsReservedNames.contains(upperStem)) {
      return '_$cleaned';
    }
    return cleaned;
  }

  /// Resolves [relativePath] under [rootDirectory] and asserts containment.
  static String resolveSafeLocalPath(
    String rootDirectory,
    String relativePath,
  ) {
    final safeRel = validateAndNormalize(relativePath);
    final rootCanonical = p.normalize(p.absolute(rootDirectory));
    final joined = p.normalize(
      p.joinAll(<String>[rootCanonical, ...safeRel.split('/')]),
    );
    if (joined != rootCanonical && !p.isWithin(rootCanonical, joined)) {
      throw StateError('Resolved path escapes destination root.');
    }
    return joined;
  }

  static bool _containsControlChars(String value) {
    for (final code in value.codeUnits) {
      if (code < 0x20 || code == 0x7F) return true;
    }
    return false;
  }

  static bool _hasUnsafeCharacters(String value) {
    return RegExp(r'[<>:"|?*]').hasMatch(value);
  }
}

enum ManifestEntryType {
  file('file'),
  directory('directory');

  const ManifestEntryType(this.wireValue);
  final String wireValue;

  static ManifestEntryType? fromWireValue(String? raw) {
    for (final type in ManifestEntryType.values) {
      if (type.wireValue == raw) return type;
    }
    return null;
  }
}

/// Single file or directory item in a [TransferManifest].
@immutable
class TransferManifestEntry {
  const TransferManifestEntry({
    required this.relativePath,
    required this.type,
    this.fileId,
    this.size = 0,
    this.mimeType,
    this.modifiedAt,
  });

  final String? fileId;
  final String relativePath;
  final ManifestEntryType type;
  final int size;
  final String? mimeType;
  final DateTime? modifiedAt;

  String get name => relativePath.split('/').last;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'fileId': ?fileId,
      'relativePath': relativePath,
      'type': type.wireValue,
      if (type == ManifestEntryType.file) 'size': size,
      'mimeType': ?mimeType,
      if (modifiedAt != null)
        'modifiedAt': modifiedAt!.toUtc().toIso8601String(),
    };
  }

  static TransferManifestEntry? tryParse(Map<String, dynamic> json) {
    final typeRaw = json['type'];
    final relRaw = json['relativePath'];
    if (typeRaw is! String || relRaw is! String) return null;

    final type = ManifestEntryType.fromWireValue(typeRaw);
    if (type == null || !TransferPathValidator.isSafeRelativePath(relRaw)) {
      return null;
    }

    final normalizedRel = relRaw.replaceAll('\\', '/');
    if (type == ManifestEntryType.directory) {
      return TransferManifestEntry(
        relativePath: normalizedRel,
        type: ManifestEntryType.directory,
      );
    }

    final fileId = json['fileId'];
    final size = json['size'];
    if (fileId is! String ||
        fileId.trim().isEmpty ||
        size is! int ||
        size < 0) {
      return null;
    }

    DateTime? modifiedAt;
    final modRaw = json['modifiedAt'];
    if (modRaw is String) {
      modifiedAt = DateTime.tryParse(modRaw)?.toUtc();
    }

    return TransferManifestEntry(
      fileId: fileId.trim(),
      relativePath: normalizedRel,
      type: ManifestEntryType.file,
      size: size,
      mimeType: json['mimeType'] as String?,
      modifiedAt: modifiedAt,
    );
  }
}

/// Complete manifest describing all files and directories in a transfer offer.
@immutable
class TransferManifest {
  const TransferManifest({
    required this.transferId,
    required this.entries,
    this.skippedCount = 0,
  });

  static const int maxEntries = 50000;

  final String transferId;
  final List<TransferManifestEntry> entries;
  final int skippedCount;

  List<TransferManifestEntry> get fileEntries => entries
      .where((e) => e.type == ManifestEntryType.file)
      .toList(growable: false);

  List<TransferManifestEntry> get directoryEntries => entries
      .where((e) => e.type == ManifestEntryType.directory)
      .toList(growable: false);

  int get totalFiles => fileEntries.length;
  int get totalDirectories => directoryEntries.length;
  int get totalBytes => fileEntries.fold<int>(0, (sum, e) => sum + e.size);

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'transferId': transferId,
      'entries': entries.map((e) => e.toJson()).toList(growable: false),
      if (skippedCount > 0) 'skippedCount': skippedCount,
    };
  }

  static TransferManifest? tryParse(Map<String, dynamic> json) {
    final transferId = json['transferId'];
    final rawEntries = json['entries'];
    if (transferId is! String ||
        transferId.trim().isEmpty ||
        rawEntries is! List ||
        rawEntries.isEmpty ||
        rawEntries.length > maxEntries) {
      return null;
    }

    final parsedEntries = <TransferManifestEntry>[];
    final seenFileIds = <String>{};
    for (final item in rawEntries) {
      if (item is! Map<String, dynamic>) return null;
      final entry = TransferManifestEntry.tryParse(item);
      if (entry == null) return null;
      if (entry.type == ManifestEntryType.file) {
        if (!seenFileIds.add(entry.fileId!)) return null;
      }
      parsedEntries.add(entry);
    }

    if (parsedEntries.every((e) => e.type == ManifestEntryType.directory) &&
        parsedEntries.isEmpty) {
      return null;
    }

    return TransferManifest(
      transferId: transferId.trim(),
      entries: List<TransferManifestEntry>.unmodifiable(parsedEntries),
      skippedCount: (json['skippedCount'] as int?) ?? 0,
    );
  }
}
