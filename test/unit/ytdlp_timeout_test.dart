import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/utils/error_text.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/download/download_engine.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/data/repositories/sqlite_download_repository.dart';
import 'package:joetube/domain/entities/download_task.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A YouTube link whose id cannot be read is handed to yt-dlp. That is fine
/// until the process never answers: the row must fail with a sentence, not sit
/// on "downloading" for ever.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory tempRoot;
  late AppDatabase database;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('joetube_timeout');
    database = AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.init();
  });

  tearDown(() async {
    await database.close();
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('a yt-dlp call that never answers fails with the timeout sentence', () async {
    final SqliteDownloadRepository repository = SqliteDownloadRepository(database);
    final DownloadEngine engine = DownloadEngine(
      repository: repository,
      paths: AppPaths(downloadRootOverride: tempRoot.path),
      ytdlpDownload: (String url, String dir, {bool audioOnly = false, bool playlist = false}) =>
          Completer<YtdlpRunResult>().future,
      ytdlpTimeout: const Duration(milliseconds: 50),
    );
    addTearDown(engine.dispose);

    await repository.upsert(DownloadTask(
      id: 'dl_slow',
      url: 'https://m.youtube.com/watch?si=abc',
      title: 'slow',
      status: DownloadStatus.queued,
      container: 'mp4',
      providerId: 'youtube',
      createdAt: DateTime.now(),
    ));

    await engine.pump();
    final DownloadTask? failed = await repository
        .byId('dl_slow')
        .timeout(const Duration(seconds: 10), onTimeout: () => null);

    expect(failed, isNotNull);
    expect(failed!.status, DownloadStatus.failed);
    expect(ErrorText.friendly(failed.errorMessage ?? ''), contains('وقت طويل'));
  });
}
