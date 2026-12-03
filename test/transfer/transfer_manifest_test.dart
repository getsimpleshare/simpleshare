import 'package:flutter_test/flutter_test.dart';
import 'package:simpleshare/core/files/file_manifest.dart';

void main() {
  group('TransferPathValidator & TransferManifest', () {
    test(
      'rejects path traversal, absolute paths, drive letters, and control characters',
      () {
        expect(
          TransferPathValidator.isSafeRelativePath('../secret.txt'),
          isFalse,
        );
        expect(
          TransferPathValidator.isSafeRelativePath('a/../../b.txt'),
          isFalse,
        );
        expect(
          TransferPathValidator.isSafeRelativePath('/etc/passwd'),
          isFalse,
        );
        expect(
          TransferPathValidator.isSafeRelativePath(r'C:\Windows\win.ini'),
          isFalse,
        );
        expect(
          TransferPathValidator.isSafeRelativePath('bad\x00name.txt'),
          isFalse,
        );
        expect(TransferPathValidator.isSafeRelativePath(''), isFalse);

        expect(
          TransferPathValidator.isSafeRelativePath('Project/assets/logo.png'),
          isTrue,
        );
        expect(
          TransferPathValidator.isSafeRelativePath('Photos 2026/café.jpg'),
          isTrue,
        );
        expect(
          TransferPathValidator.sanitizeSegment('CON.txt'),
          equals('_CON.txt'),
        );
      },
    );

    test(
      'validates manifest totals and rejects duplicate fileIds or unsafe paths',
      () {
        const manifest = TransferManifest(
          transferId: 'tx-1',
          entries: [
            TransferManifestEntry(
              relativePath: 'Proj',
              type: ManifestEntryType.directory,
            ),
            TransferManifestEntry(
              fileId: 'f1',
              relativePath: 'Proj/a.bin',
              type: ManifestEntryType.file,
              size: 1000,
            ),
            TransferManifestEntry(
              fileId: 'f2',
              relativePath: 'Proj/b.bin',
              type: ManifestEntryType.file,
              size: 500,
            ),
          ],
        );

        expect(manifest.totalFiles, equals(2));
        expect(manifest.totalDirectories, equals(1));
        expect(manifest.totalBytes, equals(1500));

        final parsed = TransferManifest.tryParse(manifest.toJson());
        expect(parsed, isNotNull);
        expect(parsed!.totalBytes, equals(1500));

        // Duplicate fileId rejected
        final duplicateParsed = TransferManifest.tryParse(<String, dynamic>{
          'transferId': 'tx-1',
          'entries': [
            {
              'fileId': 'f1',
              'relativePath': 'a.txt',
              'type': 'file',
              'size': 10,
            },
            {
              'fileId': 'f1',
              'relativePath': 'b.txt',
              'type': 'file',
              'size': 10,
            },
          ],
        });
        expect(duplicateParsed, isNull);

        // Traversal path rejected
        final unsafeParsed = TransferManifest.tryParse(<String, dynamic>{
          'transferId': 'tx-1',
          'entries': [
            {
              'fileId': 'f1',
              'relativePath': '../evil.txt',
              'type': 'file',
              'size': 10,
            },
          ],
        });
        expect(unsafeParsed, isNull);
      },
    );
  });
}
