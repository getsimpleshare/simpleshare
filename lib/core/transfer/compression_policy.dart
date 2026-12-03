import 'package:path/path.dart' as p;

/// Selective compression policy that protects throughput and CPU by skipping
/// already-compressed media, archives, binaries, and documents.
class SmartCompressionPolicy {
  const SmartCompressionPolicy._();

  static const int minCompressibleBytes = 4096; // 4 KB
  static const int maxCompressibleBytes = 64 * 1024 * 1024; // 64 MiB

  static const Set<String> _incompressibleExtensions = <String>{
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.gif',
    '.heic',
    '.heif',
    '.avif',
    '.mp4',
    '.mkv',
    '.mov',
    '.avi',
    '.webm',
    '.m4v',
    '.mp3',
    '.aac',
    '.m4a',
    '.ogg',
    '.opus',
    '.flac',
    '.zip',
    '.rar',
    '.7z',
    '.gz',
    '.bz2',
    '.xz',
    '.zst',
    '.tar',
    '.apk',
    '.ipa',
    '.exe',
    '.dll',
    '.so',
    '.pdf',
    '.docx',
    '.xlsx',
    '.pptx',
    '.odt',
    '.ods',
    '.woff',
    '.woff2',
    '.br',
  };

  static const Set<String> _compressibleTextExtensions = <String>{
    '.txt',
    '.log',
    '.json',
    '.xml',
    '.html',
    '.htm',
    '.css',
    '.js',
    '.mjs',
    '.ts',
    '.tsx',
    '.jsx',
    '.dart',
    '.kt',
    '.java',
    '.py',
    '.c',
    '.cpp',
    '.h',
    '.hpp',
    '.rs',
    '.go',
    '.md',
    '.csv',
    '.tsv',
    '.yaml',
    '.yml',
    '.toml',
    '.ini',
    '.conf',
    '.svg',
    '.sql',
    '.sh',
    '.bat',
    '.ps1',
  };

  /// Returns `true` only when [compressionEnabled] is active, the file is
  /// within practical text-compression size bounds, and its extension/MIME type
  /// indicates un-compressed textual content.
  static bool shouldCompress({
    required bool compressionEnabled,
    required String fileName,
    required int fileSize,
    String? mimeType,
  }) {
    if (!compressionEnabled) return false;
    if (fileSize < minCompressibleBytes || fileSize > maxCompressibleBytes) {
      return false;
    }

    final ext = p.extension(fileName).toLowerCase();
    if (_incompressibleExtensions.contains(ext)) {
      return false;
    }
    if (_compressibleTextExtensions.contains(ext)) {
      return true;
    }

    final mime = (mimeType ?? '').toLowerCase();
    if (mime.startsWith('text/') ||
        mime == 'application/json' ||
        mime == 'application/xml' ||
        mime == 'image/svg+xml' ||
        mime == 'application/javascript') {
      return true;
    }
    return false;
  }
}
