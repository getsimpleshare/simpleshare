import 'package:flutter_test/flutter_test.dart';
import 'package:simpleshare/core/files/file_storage_contract.dart';

void main() {
  group('FileDescriptor contract', () {
    test('retains metadata for desktop paths and Android SAF URIs', () {
      const safFile = FileDescriptor(
        id: 'file-1',
        name: 'photo.jpg',
        sizeBytes: 204800,
        relativePath: 'Vacation/photo.jpg',
        mimeType: 'image/jpeg',
        uriOrPath:
            'content://com.android.providers.media.documents/document/42',
      );

      expect(safFile.name, equals('photo.jpg'));
      expect(safFile.sizeBytes, equals(204800));
      expect(safFile.relativePath, equals('Vacation/photo.jpg'));
      expect(safFile.uriOrPath, startsWith('content://'));
    });
  });
}
