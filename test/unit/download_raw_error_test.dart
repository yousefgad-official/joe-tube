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

/// The row must say what happened in Arabic, but the raw reason yt-dlp gave is
/// the only thing that tells a refusal apart from a broken file. It is kept
/// verbatim on the task and translated only for display.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory tempRoot;
  late AppDatabase database;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('joetube_raw');
    database = AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.init();
  });

  tearDown(() async {
    await database.close();
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('a refused download keeps the raw sentence and shows Arabic', () async {
    const String raw = "ERROR: [youtube] TSLCBGGXFLE: Sign in to confirm you're not a bot.";
    final SqliteDownloadRepository repository = SqliteDownloadRepository(database);
    final Completer<DownloadTask> failed = Completer<DownloadTask>();
    final DownloadEngine engine = DownloadEngine(
      repository: repository,
      paths: AppPaths(downloadRootOverride: tempRoot.path),
      onFailed: (DownloadTask task) {
        if (!failed.isCompleted) {
          failed.complete(task);
        }
      },
      ytdlpDownload: (String url, String dir, {bool audioOnly = false, bool playlist = false, String? taskId}) async =>
          const YtdlpRunResult(exitCode: 1, path: '', output: '', error: raw),
    );
    addTearDown(engine.dispose);

    final DownloadTask task = DownloadTask(
      id: 'dl_refused',
      url: 'https://www.youtube.com/watch?v=TSLCBGGXFLE',
      title: 'clip',
      status: DownloadStatus.queued,
      container: 'mp4',
      providerId: 'youtube',
      bytesDownloaded: 0,
      speedBps: 0,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    await repository.upsert(task);

    await engine.pump();
    final DownloadTask finished = await failed.future.timeout(const Duration(seconds: 10));

    expect(finished.status, DownloadStatus.failed);
    expect(finished.errorMessage, contains('Sign in to confirm'));
    expect(ErrorText.friendly(finished.errorMessage ?? ''), contains('مالوش حساب'));
  });
}
