import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/data/repositories/file_storage_repository.dart';
import 'package:joetube/domain/entities/library_entities.dart';

/// The storage screen offers to delete "duplicates". A wrong group there
/// deletes a file the user wanted, so these tests pin down when two files may be
/// called the same.
void main() {
  // The storage walk asks the platform for the cache folder, so the binding has
  // to exist even though nothing is drawn.
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('joetube_storage');
    // The storage walk asks the platform for the cache folder; point that at the
    // temp directory so the test exercises the real code path.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall call) async => root.path,
    );
  });

  tearDown(() async {
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  FileStorageRepository repository() => FileStorageRepository(AppPaths(downloadRootOverride: root.path));

  test('two identical files are reported as duplicates', () async {
    final List<int> bytes = List<int>.generate(4096, (int i) => i % 251);
    File('${root.path}/one.mp4').writeAsBytesSync(bytes);
    File('${root.path}/two.mp4').writeAsBytesSync(bytes);

    final StorageReport report = await repository().report();

    expect(report.duplicateGroups, hasLength(1));
    expect(report.duplicateGroups.first, hasLength(2));
  });

  test('files of the same size with different content are not duplicates', () async {
    File('${root.path}/a.mp4').writeAsBytesSync(List<int>.filled(4096, 1));
    File('${root.path}/b.mp4').writeAsBytesSync(List<int>.filled(4096, 2));

    final StorageReport report = await repository().report();

    expect(report.duplicateGroups, isEmpty);
  });

  test('unreadable files are never grouped as duplicates', () async {
    // A directory named like a media file cannot be read as a file, so hashing
    // fails the same way for both. Neither may be called a duplicate.
    Directory('${root.path}/broken.mp4').createSync();
    Directory('${root.path}/broken2.mp4').createSync();

    final StorageReport report = await repository().report();

    expect(report.duplicateGroups, isEmpty);
  });

  test('a zero total does not break the storage bar maths', () async {
    // With nothing on disk every slice is zero; the bar must still build.
    final StorageReport report = await repository().report();

    expect(report.videosBytes, 0);
    expect(report.audioBytes, 0);
    expect(report.otherBytes, 0);
    expect(report.duplicateGroups, isEmpty);
  });
}
