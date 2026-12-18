import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/app_services.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/data/repositories/file_storage_repository.dart';
import 'package:joetube/domain/entities/download_task.dart';
import 'package:joetube/domain/entities/media_item.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Deleting a duplicate has to leave no row anywhere pointing at the file it
/// removed: not the library, not the download queue, not the local file list.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  test('the cleaner forgets the file in every table that stored its path', () async {
    final Directory root = Directory.systemTemp.createTempSync('cleaner_test');
    final AppServices services = AppServices(
      database: AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath),
      paths: AppPaths(supportRootOverride: root.path, downloadRootOverride: root.path),
    );
    final File file = File('${root.path}/clip.mp4')..writeAsBytesSync(<int>[1, 2, 3]);

    await services.mediaRepository.upsert(MediaItem(
      id: 'm1',
      title: 'clip',
      kind: MediaKind.video,
      sourceType: MediaSourceType.localFile,
      sourceId: file.path,
      localPath: file.path,
    ));
    await services.downloadRepository.upsert(DownloadTask(
      id: 'dl1',
      url: 'https://example.com/v',
      title: 'clip',
      status: DownloadStatus.completed,
      container: 'mp4',
      filePath: file.path,
      createdAt: DateTime.now(),
    ));
    final Database db = await services.database.database;
    await db.insert('local_files', <String, Object?>{
      'id': 'lf1',
      'path': file.path,
      'mime_type': 'video/mp4',
      'size_bytes': 3,
      'added_at': DateTime.now().toIso8601String(),
    });

    final FileStorageRepository storage = FileStorageRepository(
      services.paths,
      onFileDeleted: (String path) async {
        await services.mediaRepository.deleteWhereLocalPath(path);
        await db.delete('download_tasks', where: 'file_path = ?', whereArgs: <Object?>[path]);
        await db.delete('local_files', where: 'path = ?', whereArgs: <Object?>[path]);
      },
    );

    await storage.deleteDuplicateFiles();

    expect(await services.mediaRepository.byId('m1'), isNull);
    expect(await services.downloadRepository.byId('dl1'), isNull);
    expect(await db.query('local_files', where: 'path = ?', whereArgs: <Object?>[file.path]), isEmpty);
    await services.database.close();
    root.deleteSync(recursive: true);
  });
}
