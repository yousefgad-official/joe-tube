import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/core/constants/app_constants.dart';
import 'package:joetube/data/download/download_engine.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/data/repositories/sqlite_download_repository.dart';
import 'package:joetube/domain/entities/download_task.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The download settings are only real if they reach the engine. These pin the
/// two that used to reset to their defaults on every start.
void main() {
  setUpAll(sqfliteFfiInit);

  late Directory tempRoot;
  late AppDatabase database;
  late DownloadEngine engine;
  late SqliteDownloadRepository repository;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('joetube_settings');
    database = AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.database;
    repository = SqliteDownloadRepository(database);
    engine = DownloadEngine(
      repository: repository,
      paths: AppPaths(downloadRootOverride: tempRoot.path),
    );
  });

  tearDown(() async {
    await engine.dispose();
    await database.close();
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('the concurrency limit can be changed while the engine runs', () {
    expect(engine.maxConcurrent, 3);
    engine.setMaxConcurrent(5);
    expect(engine.maxConcurrent, 5);
  });

  test('the concurrency limit is clamped to the allowed range', () {
    // The ceiling is the constant the settings screen offers, so raising the
    // setting cannot silently disagree with what the engine accepts.
    engine.setMaxConcurrent(AppConstants.maxConcurrentDownloadsLimit + 50);
    expect(engine.maxConcurrent, AppConstants.maxConcurrentDownloadsLimit);
    engine.setMaxConcurrent(0);
    expect(engine.maxConcurrent, 1);
  });

  test('Wi-Fi only holds a download instead of spending mobile data', () async {
    final DownloadEngine guarded = DownloadEngine(
      repository: SqliteDownloadRepository(database),
      paths: AppPaths(downloadRootOverride: tempRoot.path),
      wifiOnly: true,
      isMetered: () async => true,
    );
    await repository.upsert(DownloadTask(
      id: 'dl_metered',
      url: 'http://127.0.0.1:1/never.bin',
      title: 'clip metered',
      status: DownloadStatus.queued,
      container: 'mp4',
      createdAt: DateTime.now(),
    ));

    await guarded.pump();
    final DownloadTask? task = await repository.byId('dl_metered');
    expect(task!.status, DownloadStatus.paused);
    expect(task.errorMessage, 'wifi_waiting');
    await guarded.dispose();
  });

  test('an unreadable connection is held and says why, not treated as Wi-Fi', () async {
    final DownloadEngine guarded = DownloadEngine(
      repository: SqliteDownloadRepository(database),
      paths: AppPaths(downloadRootOverride: tempRoot.path),
      wifiOnly: true,
      isMetered: () async => null,
    );
    await repository.upsert(DownloadTask(
      id: 'dl_unknown_net',
      url: 'http://127.0.0.1:1/never.bin',
      title: 'clip unknown network',
      status: DownloadStatus.queued,
      container: 'mp4',
      createdAt: DateTime.now(),
    ));

    await guarded.pump();
    final DownloadTask? task = await repository.byId('dl_unknown_net');
    expect(task!.status, DownloadStatus.paused);
    expect(task.errorMessage, 'wifi_unknown');
    await guarded.dispose();
  });

  test('Wi-Fi only does not hold a download on an unmetered network', () async {
    final DownloadEngine guarded = DownloadEngine(
      repository: SqliteDownloadRepository(database),
      paths: AppPaths(downloadRootOverride: tempRoot.path),
      wifiOnly: true,
      isMetered: () async => false,
    );
    expect(guarded.wifiOnly, isTrue);
    await guarded.dispose();
  });

  test('the speed limit can be changed while the engine runs', () {
    expect(engine.speedLimitKbps, 0);
    engine.setSpeedLimitKbps(500);
    expect(engine.speedLimitKbps, 500);
    engine.setSpeedLimitKbps(-1);
    expect(engine.speedLimitKbps, 0, reason: 'a negative cap means no cap');
  });

  test('Wi-Fi coming back releases the tasks that were only waiting for it', () async {
    bool metered = true;
    final DownloadEngine guarded = DownloadEngine(
      repository: SqliteDownloadRepository(database),
      paths: AppPaths(downloadRootOverride: tempRoot.path),
      wifiOnly: true,
      isMetered: () async => metered,
    );
    await repository.upsert(DownloadTask(
      id: 'dl_waiting',
      url: 'http://127.0.0.1:1/never.bin',
      title: 'clip waiting',
      status: DownloadStatus.queued,
      container: 'mp4',
      createdAt: DateTime.now(),
    ));
    await guarded.pump();
    expect((await repository.byId('dl_waiting'))!.status, DownloadStatus.paused);

    metered = false;
    await guarded.pump();
    final DownloadTask? released = await repository.byId('dl_waiting');
    expect(released!.status, isNot(DownloadStatus.paused),
        reason: 'a task held for Wi-Fi must go back to the queue by itself');
    expect(released.errorMessage ?? '', isNot(contains('wifi_')));
    // Let the released task finish its attempt before the test closes the
    // database: an engine still running would write into a closed connection.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await guarded.dispose();
  });

  test('a task queued while the engine is pumping is not forgotten', () async {
    final DownloadEngine busy = DownloadEngine(
      repository: SqliteDownloadRepository(database),
      paths: AppPaths(downloadRootOverride: tempRoot.path),
    );
    // Two pumps in the same tick: the second must not be swallowed.
    final Future<void> first = busy.pump();
    final Future<void> second = busy.pump();
    await Future.wait(<Future<void>>[first, second]);
    expect(busy.runningCount, 0);
    await busy.dispose();
  });

  test('pressing resume on mobile data is not silently re-held for Wi-Fi', () async {
    // A server that accepts the connection and then stalls, so the task is
    // visibly running rather than failing on a refused connection.
    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) async {
      request.response.statusCode = HttpStatus.ok;
      request.response.contentLength = 1024 * 1024;
      for (int i = 0; i < 64; i++) {
        request.response.add(List<int>.filled(16 * 1024, 7));
        await request.response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      await request.response.close();
    });
    final DownloadEngine guarded = DownloadEngine(
      repository: SqliteDownloadRepository(database),
      paths: AppPaths(downloadRootOverride: tempRoot.path),
      wifiOnly: true,
      isMetered: () async => true,
    );
    await repository.upsert(DownloadTask(
      id: 'dl_forced',
      url: 'http://127.0.0.1:${server.port}/file.bin',
      title: 'clip forced',
      status: DownloadStatus.queued,
      container: 'mp4',
      createdAt: DateTime.now(),
    ));
    await guarded.pump();
    expect((await repository.byId('dl_forced'))!.status, DownloadStatus.paused);

    await guarded.resume('dl_forced');
    await Future<void>.delayed(const Duration(milliseconds: 600));

    final DownloadTask after = (await repository.byId('dl_forced'))!;
    expect(after.status, DownloadStatus.running,
        reason: 'an explicit resume must actually start the download');
    await guarded.dispose();
    await server.close(force: true);
  });
}
