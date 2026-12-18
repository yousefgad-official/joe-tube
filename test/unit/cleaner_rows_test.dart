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
    // Two identical files: the cleaner only removes the second copy.
    final File file = File('${root.path}/clip.mp4')..writeAsBytesSync(<int>[1, 2, 3, 4, 5, 6]);
    final File copy = File('${root.path}/clip copy.mp4')..writeAsBytesSync(<int>[1, 2, 3, 4, 5, 6]);

    await services.mediaRepository.upsert(MediaItem(
      id: 'm1',
      title: 'clip',
      kind: MediaKind.video,
      sourceType: MediaSourceType.localFile,
      sourceId: file.path,
      localPath: file.path,
    ));
    await services.mediaRepository.upsert(MediaItem(
      id: 'm2',
      title: 'clip copy',
      kind: MediaKind.video,
      sourceType: MediaSourceType.localFile,
      sourceId: copy.path,
      localPath: copy.path,
    ));
    await services.downloadRepository.upsert(DownloadTask(
      id: 'dl1',
      url: 'https://example.com/a',
      title: 'clip',
      status: DownloadStatus.completed,
      container: 'mp4',
      filePath: file.path,
      createdAt: DateTime.now(),
    ));
    await services.downloadRepository.upsert(DownloadTask(
      id: 'dl2',
      url: 'https://example.com/b',
      title: 'clip copy',
      status: DownloadStatus.completed,
      container: 'mp4',
      filePath: copy.path,
      createdAt: DateTime.now(),
    ));
    final Database db = await services.database.database;
    for (final String path in <String>[file.path, copy.path]) {
      await db.insert('local_files', <String, Object?>{
        'id': 'lf-${path.hashCode}',
        'path': path,
        'mime_type': 'video/mp4',
        'size_bytes': 6,
        'added_at': DateTime.now().toIso8601String(),
      });
    }

    final FileStorageRepository storage = FileStorageRepository(
      services.paths,
      onFileDeleted: (String path) async {
        await services.mediaRepository.deleteWhereLocalPath(path);
        await db.delete('download_tasks', where: 'file_path = ?', whereArgs: <Object?>[path]);
        await db.delete('local_files', where: 'path = ?', whereArgs: <Object?>[path]);
      },
    );

    await storage.deleteDuplicateFiles();

    // The cleaner keeps one copy and deletes the other; every table that stored
    // the deleted path must have forgotten it.
    final bool keptFirst = file.existsSync();
    final String deleted = keptFirst ? copy.path : file.path;
    expect(keptFirst ^ copy.existsSync(), isTrue, reason: 'exactly one copy is left');
    final List<Map<String, Object?>> rows = await db.query('media_items');
    expect(rows.map((Map<String, Object?> r) => r['local_path']), isNot(contains(deleted)));
    expect(await db.query('download_tasks', where: 'file_path = ?', whereArgs: <Object?>[deleted]), isEmpty);
    expect(await db.query('local_files', where: 'path = ?', whereArgs: <Object?>[deleted]), isEmpty);
    await services.database.close();
    root.deleteSync(recursive: true);
  });
}
