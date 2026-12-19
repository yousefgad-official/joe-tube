import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/download/download_engine.dart';
import 'package:joetube/data/media/library_rescan_service.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/data/platform/disk_info.dart';
import 'package:joetube/data/repositories/sqlite_download_repository.dart';
import 'package:joetube/domain/entities/media_item.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A phone that shows zero in the library while a gigabyte of video sits in
/// the download folder: the app's data was cleared by a reinstall and the files
/// stayed. The scan has to bring them back without downloading anything.
class _QuietEngine extends DownloadEngine {
  _QuietEngine({required super.repository, required super.paths});

  @override
  Future<void> pump() async {}
}

class _FakeDisk extends DiskInfo {
  @override
  Future<int?> freeBytes(String path) async => 1 << 30;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory root;
  late AppServices services;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('joetube_rescan');
    final AppDatabase database =
        AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.init();
    final AppPaths paths = AppPaths(downloadRootOverride: root.path, supportRootOverride: root.path);
    services = AppServices(
      database: database,
      paths: paths,
      downloadEngine: _QuietEngine(repository: SqliteDownloadRepository(database), paths: paths),
      diskInfo: _FakeDisk(),
    );
  });

  tearDown(() async {
    await services.database.close();
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  LibraryRescanService scanner() => LibraryRescanService(
        downloadRoot: () => services.paths.downloadRoot(),
        importService: services.importService,
      );

  test('files the database lost are found again, and only once', () async {
    // The names yt-dlp writes: the title, truncated, with the container.
    File('${root.path}/القرآن الكريم كاملا.mp4').writeAsBytesSync(List<int>.filled(2048, 7));
    File('${root.path}/Ahmed Saad - track.m4a').writeAsBytesSync(List<int>.filled(1024, 3));
    File('${root.path}/notes.txt').writeAsStringSync('not media');

    final RescanResult first = await scanner().scan();
    expect(first.found, 2, reason: 'the text file is not a media file');
    expect(first.imported, 2);

    final List<MediaItem> items = await services.mediaRepository.list(limit: 50);
    expect(items.length, 2);
    expect(items.where((MediaItem i) => i.kind == MediaKind.video).length, 1);
    expect(items.where((MediaItem i) => i.kind == MediaKind.audio).length, 1);

    final RescanResult second = await scanner().scan();
    expect(second.found, 2);
    expect(second.imported, 0, reason: 'a second scan must not duplicate rows');
    expect((await services.mediaRepository.list(limit: 50)).length, 2);
  });

  test('a subfolder is walked too', () async {
    final Directory nested = Directory('${root.path}/قناة/2026')..createSync(recursive: true);
    File('${nested.path}/video.mp4').writeAsBytesSync(List<int>.filled(64, 1));

    final RescanResult result = await scanner().scan();
    expect(result.imported, 1);
  });
}
