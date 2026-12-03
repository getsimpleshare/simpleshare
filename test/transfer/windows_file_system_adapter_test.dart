import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpleshare/core/files/windows_file_system_adapter.dart';

void main() {
  group('WindowsFileSystemAdapter', () {
    late Directory tempRoot;
    late WindowsFileSystemAdapter adapter;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      tempRoot = await Directory.systemTemp.createTemp('simpleshare_fs_test_');
      adapter = WindowsFileSystemAdapter(
        preferences: prefs,
        overrideRootDirectory: p.join(tempRoot.path, 'dest'),
      );
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test(
      'collects nested folders, empty directories, and Unicode filenames',
      () async {
        final projectDir = Directory(p.join(tempRoot.path, 'Project Docs'));
        final nestedDir = Directory(
          p.join(projectDir.path, 'assets', 'empty_sub'),
        );
        await nestedDir.create(recursive: true);

        final file1 = File(p.join(projectDir.path, 'résumé 2026.pdf'));
        await file1.writeAsBytes(List<int>.filled(128, 7));

        final file2 = File(p.join(projectDir.path, 'assets', 'notes.txt'));
        await file2.writeAsString('hello simpleshare');

        final result = await adapter.collectFromPaths([projectDir.path]);

        expect(result.sources, hasLength(2));
        expect(
          result.sources.map((s) => s.relativePath),
          containsAll([
            'Project Docs/résumé 2026.pdf',
            'Project Docs/assets/notes.txt',
          ]),
        );
        expect(
          result.directoryPaths,
          containsAll([
            'Project Docs',
            'Project Docs/assets',
            'Project Docs/assets/empty_sub',
          ]),
        );
        expect(
          result.sources.fold<int>(0, (sum, s) => sum + s.size),
          equals(128 + 'hello simpleshare'.length),
        );
      },
    );
  });
}
