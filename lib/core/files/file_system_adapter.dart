import 'package:simpleshare/core/files/file_destination.dart';
import 'package:simpleshare/core/files/file_source.dart';

/// Platform abstraction for picking files/folders and writing received transfers
/// without tying the transfer engine to OS-specific filesystem assumptions.
abstract interface class FileSystemAdapter {
  Future<PickSelectionResult> pickFiles();
  Future<PickSelectionResult> pickMedia();
  Future<PickSelectionResult> pickFolder();

  Future<List<FileSource>> resolveDroppedPaths(List<String> paths);

  Future<String?> pickDestinationDirectory();
  Future<String> getDestinationDisplayName();
  Future<bool> hasValidDestination();

  Future<void> ensureDirectory(String relativePath);
  Future<bool> hasConflict(String relativePath);

  Future<FileDestination> createDestination({
    required String relativePath,
    String mimeType = 'application/octet-stream',
  });

  Future<bool> openDestinationLocation();
}
