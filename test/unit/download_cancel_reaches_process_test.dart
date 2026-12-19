import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/download/download_engine.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/data/repositories/sqlite_download_repository.dart';
import 'package:joetube/domain/entities/download_task.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A device report said the stop button did not stop: the row said cancelled
/// while yt-dlp kept writing bytes to the phone. The engine now kills the
/// process first and only then marks the row.
class _BlockingYtdlp {
  final Completer<YtdlpRunResult> gate = Completer<YtdlpRunResult>();
  final List<String?> ids = <String?>[];

  Future<YtdlpRunResult> call(
    String url,
    String directory, {
    bool audioOnly = false,
    bool playlist = false,
    String? taskId,
  }) {
    ids.add(taskId);
    return gate.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  late Directory root;
  late AppDatabase database;
  late SqliteDownloadRepository repository;
  late _BlockingYtdlp ytdlp;
  late DownloadEngine engine;
  final List<String> killed = <String>[];
  DownloadStatus? statusWhenKilled;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('joetube_cancel');
    database = AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.init();
    repository = SqliteDownloadRepository(database);
    ytdlp = _BlockingYtdlp();
    killed.clear();
    statusWhenKilled = null;
    engine = DownloadEngine(
      repository: repository,
      paths: AppPaths(downloadRootOverride: root.path, supportRootOverride: root.path),
      ytdlpDownload: ytdlp.call,
      ytdlpCancel: (String taskId) async {
        killed.add(taskId);
        // The row must still say it is running at this moment: marking it
        // cancelled before the process dies is the bug the user saw.
        statusWhenKilled = (await repository.byId(taskId))?.status;
        return true;
      },
    );
  });

  tearDown(() async {
    await database.close();
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  test('cancel kills the process before the row says cancelled', () async {
    const String id = 'task-1';
    await repository.upsert(DownloadTask(
      id: id,
      url: 'https://www.youtube.com/watch?v=abc',
      title: 'فيديو',
      status: DownloadStatus.queued,
      container: 'mp4',
      providerId: 'ytdlp',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ));

    unawaited(engine.pump());
    // Give the engine the moment it needs to take the task and call yt-dlp.
    for (int i = 0; i < 40 && ytdlp.ids.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    expect(ytdlp.ids, <String?>[id], reason: 'the download never started');

    await engine.cancel(id);

    expect(killed, <String>[id], reason: 'the yt-dlp process was never killed');
    expect(statusWhenKilled, isNot(DownloadStatus.canceled),
        reason: 'the row was marked cancelled while the process was still running');
    // The killed process ends with an error, which is what the queue sees.
    ytdlp.gate.completeError(const YtdlpDownloadException('process killed'));
    for (int i = 0; i < 40; i++) {
      if ((await repository.byId(id))?.status == DownloadStatus.canceled) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    expect((await repository.byId(id))?.status, DownloadStatus.canceled);
  });
}
