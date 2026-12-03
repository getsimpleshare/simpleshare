import 'package:flutter/foundation.dart';

/// Phase 2+ architectural seam for platform-agnostic file sources and
/// destinations (supporting Android Storage Access Framework URIs as well as
/// direct desktop filesystem paths without assuming raw paths everywhere).
@immutable
class FileDescriptor {
  const FileDescriptor({
    required this.id,
    required this.name,
    required this.sizeBytes,
    this.relativePath,
    this.mimeType,
    this.uriOrPath,
  });

  final String id;
  final String name;
  final int sizeBytes;
  final String? relativePath;
  final String? mimeType;
  final String? uriOrPath;
}

/// Contract that Phase 2+ native and browser transfer engines will share
/// for streaming bytes directly to/from disk or Android SAF content URIs.
abstract interface class FileStreamAdapter {
  Stream<List<int>> openRead(FileDescriptor descriptor);
  Future<void> writeFromStream(
    FileDescriptor descriptor,
    Stream<List<int>> chunks,
  );
}
