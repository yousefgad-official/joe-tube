import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/utils/error_text.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:joetube/data/download/download_engine.dart';
import 'package:joetube/data/platform/app_paths.dart';
import 'package:joetube/data/repositories/sqlite_download_repository.dart';
import 'package:joetube/domain/entities/download_task.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A local HTTP server so the engine is exercised against real sockets,
/// real Range headers and a real file on disk - not a mock.
class _TestServer {
  HttpServer? _server;
  final List<String?> rangeHeaders = <String?>[];

  int get port => _server!.port;

  String get url => 'http://127.0.0.1:$port/file.bin';

  Future<void> start(List<int> payload, {bool supportRange = true}) async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen((HttpRequest request) async {
      rangeHeaders.add(request.headers.value(HttpHeaders.rangeHeader));
      final String? range = request.headers.value(HttpHeaders.rangeHeader);
      request.response.headers.contentType = ContentType.binary;
      if (supportRange && range != null && range.startsWith('bytes=')) {
        final int start = int.parse(range.substring(6).split('-').first);
        final List<int> slice = payload.sublist(start.clamp(0, payload.length));
        request.response.statusCode = HttpStatus.partialContent;
        request.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-${payload.length - 1}/${payload.length}',
        );
        request.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
        request.response.contentLength = slice.length;
        request.response.add(slice);
      } else {
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.set(
          HttpHeaders.acceptRangesHeader,
          supportRange ? 'bytes' : 'none',
        );
        request.response.contentLength = payload.length;
        request.response.add(payload);
      }
      await request.response.close();
    });
  }

  Future<void> stop() async => _server?.close(force: true);
}

void main() {
  setUpAll(sqfliteFfiInit);

  late Directory tempRoot;
  late AppDatabase database;
  late SqliteDownloadRepository repository;
  late DownloadEngine engine;
  final List<int> payload = List<int>.generate(256 * 1024, (int i) => i % 251);
  final String expectedHash = sha256.convert(payload).toString();

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('joetube_test');
    database = AppDatabase(factory: databaseFactoryFfi, overridePath: inMemoryDatabasePath);
    await database.database;
    repository = SqliteDownloadRepository(database);
    engine = DownloadEngine(
      repository: repository,
      paths: AppPaths(downloadRootOverride: tempRoot.path),
      maxConcurrent: 2,
    );
  });

  tearDown(() async {
    await engine.dispose();
    await database.close();
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('downloads a file to disk with the right bytes and SHA-256', () async {
    final _TestServer server = _TestServer();
    await server.start(payload);
    await repository.upsert(DownloadTask(
      id: 'dl_full',
      url: server.url,
      title: 'clip one',
      status: DownloadStatus.queued,
      container: 'mp4',
      totalBytes: payload.length,
      createdAt: DateTime.now(),
    ));

    await engine.pump();
    final Stopwatch watch = Stopwatch()..start();
    DownloadTask? done;
    while (watch.elapsed < const Duration(seconds: 20)) {
      done = await repository.byId('dl_full');
      if (done != null && done.status.isFinished) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    expect(done, isNotNull);
    expect(done!.status, DownloadStatus.completed);
    expect(done.bytesDownloaded, payload.length);
    expect(done.checksum, expectedHash);
    expect(done.filePath, isNotNull);

    final File file = File(done.filePath!);
    expect(file.existsSync(), isTrue);
    expect(await file.length(), payload.length);
    expect(sha256.convert(await file.readAsBytes()).toString(), expectedHash);
    // Organised into Videos/ because the quality label is unknown.
    expect(done.filePath, contains('Videos'));

    await server.stop();
  });

  test('resumes from a partial file using a Range request', () async {
    final _TestServer server = _TestServer();
    await server.start(payload);
    final Directory videos = Directory('${tempRoot.path}/Videos')..createSync(recursive: true);
    final File partial = File('${videos.path}/clip two.mp4');
    const int alreadyHave = 100000;
    await partial.writeAsBytes(payload.sublist(0, alreadyHave));

    await repository.upsert(DownloadTask(
      id: 'dl_resume',
      url: server.url,
      title: 'clip two',
      status: DownloadStatus.queued,
      container: 'mp4',
      totalBytes: payload.length,
      bytesDownloaded: alreadyHave,
      supportsResume: true,
      filePath: partial.path,
      createdAt: DateTime.now(),
    ));

    await engine.pump();
    final Stopwatch watch = Stopwatch()..start();
    DownloadTask? task;
    while (watch.elapsed < const Duration(seconds: 20)) {
      task = await repository.byId('dl_resume');
      if (task != null && task.status.isFinished) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    expect(task!.status, DownloadStatus.completed);
    expect(task.bytesDownloaded, payload.length);
    expect(server.rangeHeaders.any((String? h) => h == 'bytes=$alreadyHave-'), isTrue,
        reason: 'the engine must ask for the remaining bytes');
    expect(sha256.convert(await File(task.filePath!).readAsBytes()).toString(), expectedHash);
    // The stored digest has to cover the whole file, not only the part that was
    // fetched in this run.
    expect(task.checksum, expectedHash, reason: 'a resumed download must store the full-file digest');

    await server.stop();
  });

  test('a cancelled download leaves no fragment behind', () async {
    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final List<int> payload = List<int>.generate(2 * 1024 * 1024, (int i) => i % 251);
    server.listen((HttpRequest request) async {
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      request.response.contentLength = payload.length;
      // Slow enough that the cancel lands mid-flight.
      for (int offset = 0; offset < payload.length; offset += 64 * 1024) {
        request.response.add(payload.sublist(offset, (offset + 64 * 1024).clamp(0, payload.length)));
        await request.response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 40));
      }
      await request.response.close();
    });

    await repository.upsert(DownloadTask(
      id: 'dl_cancel',
      url: 'http://127.0.0.1:${server.port}/big.bin',
      title: 'clip five',
      status: DownloadStatus.queued,
      container: 'mp4',
      createdAt: DateTime.now(),
    ));
    await engine.pump();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final DownloadTask? running = await repository.byId('dl_cancel');
    final String? path = running?.filePath;
    await engine.cancel('dl_cancel');

    final Stopwatch watch = Stopwatch()..start();
    DownloadTask? task;
    while (watch.elapsed < const Duration(seconds: 15)) {
      task = await repository.byId('dl_cancel');
      if (task != null && task.status == DownloadStatus.canceled) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    expect(task?.status, DownloadStatus.canceled);
    expect(task?.filePath, isNull, reason: 'a cancelled task owns no file');
    if (path != null) {
      expect(File(path).existsSync(), isFalse, reason: 'the half file must be deleted');
    }
    await server.close(force: true);
  });

  test('a failed download keeps its file path and the bytes it already has', () async {
    final HttpServer failing = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    failing.listen((HttpRequest request) async {
      request.response.statusCode = HttpStatus.internalServerError;
      await request.response.close();
    });
    await repository.upsert(DownloadTask(
      id: 'dl_fail',
      url: 'http://127.0.0.1:${failing.port}/file.bin',
      title: 'clip four',
      status: DownloadStatus.queued,
      container: 'mp4',
      createdAt: DateTime.now(),
    ));

    await engine.pump();
    final Stopwatch watch = Stopwatch()..start();
    DownloadTask? task;
    while (watch.elapsed < const Duration(seconds: 20)) {
      task = await repository.byId('dl_fail');
      if (task != null && task.status.isFinished) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    expect(task!.status, DownloadStatus.failed);
    // The path was chosen before the request failed; losing it here is what made
    // a retry start a second file and orphan the first.
    expect(task.filePath, isNotNull);
    expect(task.errorMessage, isNotNull);

    await failing.close(force: true);
  });

  test('a server without range support restarts instead of corrupting', () async {
    final _TestServer server = _TestServer();
    await server.start(payload, supportRange: false);
    final Directory videos = Directory('${tempRoot.path}/Videos')..createSync(recursive: true);
    await File('${videos.path}/clip three.mp4').writeAsBytes(payload.sublist(0, 5000));

    await repository.upsert(DownloadTask(
      id: 'dl_norange',
      url: server.url,
      title: 'clip three',
      status: DownloadStatus.queued,
      container: 'mp4',
      totalBytes: payload.length,
      bytesDownloaded: 5000,
      supportsResume: true,
      filePath: '${videos.path}/clip three.mp4',
      createdAt: DateTime.now(),
    ));

    await engine.pump();
    final Stopwatch watch = Stopwatch()..start();
    DownloadTask? task;
    while (watch.elapsed < const Duration(seconds: 20)) {
      task = await repository.byId('dl_norange');
      if (task != null && task.status.isFinished) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    expect(task!.status, DownloadStatus.completed);
    expect(sha256.convert(await File(task.filePath!).readAsBytes()).toString(), expectedHash);
    await server.stop();
  });

  test('a failing URL marks the task failed with a readable message', () async {
    await repository.upsert(DownloadTask(
      id: 'dl_bad',
      url: 'http://127.0.0.1:9/nothing',
      title: 'broken',
      status: DownloadStatus.queued,
      container: 'mp4',
      createdAt: DateTime.now(),
    ));
    await engine.pump();
    final Stopwatch watch = Stopwatch()..start();
    DownloadTask? task;
    while (watch.elapsed < const Duration(seconds: 20)) {
      task = await repository.byId('dl_bad');
      if (task != null && task.status.isFinished) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(task!.status, DownloadStatus.failed);
    expect(task.errorMessage, isNotNull);
    expect(task.errorMessage!.isNotEmpty, isTrue);
  });

  test('completed URL is detected as a duplicate', () async {
    final _TestServer server = _TestServer();
    await server.start(payload);
    await repository.upsert(DownloadTask(
      id: 'dl_dup',
      url: server.url,
      title: 'dup',
      status: DownloadStatus.completed,
      container: 'mp4',
      createdAt: DateTime.now(),
    ));
    expect(await repository.existsCompletedForUrl(server.url), isTrue);
    expect(await repository.existsCompletedForUrl('${server.url}?other=1'), isFalse);
    await server.stop();
  });

  test('interrupted tasks are turned back into paused on launch', () async {
    await repository.upsert(DownloadTask(
      id: 'dl_interrupted',
      url: 'http://127.0.0.1:9/x',
      title: 'x',
      status: DownloadStatus.running,
      container: 'mp4',
      createdAt: DateTime.now(),
    ));
    final int changed = await repository.recoverInterrupted();
    expect(changed, 1);
    expect((await repository.byId('dl_interrupted'))!.status, DownloadStatus.paused);
  });

  test('HLS playlist is downloaded segment by segment', () async {
    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final List<int> segment = utf8.encode('segment-data');
    server.listen((HttpRequest request) async {
      if (request.uri.path.endsWith('.m3u8')) {
        request.response.headers.contentType = ContentType('application', 'vnd.apple.mpegurl');
        request.response.write('#EXTM3U\n#EXT-X-TARGETDURATION:6\n');
        for (int i = 1; i <= 3; i++) {
          request.response.write('#EXTINF:6.0,\nseg$i.ts\n');
        }
        request.response.write('#EXT-X-ENDLIST\n');
      } else {
        request.response.add(segment);
      }
      await request.response.close();
    });

    await repository.upsert(DownloadTask(
      id: 'dl_hls',
      url: 'http://127.0.0.1:${server.port}/master.m3u8',
      title: 'stream',
      status: DownloadStatus.queued,
      container: 'ts',
      createdAt: DateTime.now(),
    ));

    await engine.pump();
    final Stopwatch watch = Stopwatch()..start();
    DownloadTask? task;
    while (watch.elapsed < const Duration(seconds: 20)) {
      task = await repository.byId('dl_hls');
      if (task != null && task.status.isFinished) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    expect(task!.status, DownloadStatus.completed);
    final File file = File(task.filePath!);
    expect(file.existsSync(), isTrue);
    expect(await file.length(), segment.length * 3);
    await server.close(force: true);
  });

  test('a YouTube task downloads through yt-dlp, not HTTP', () async {
    final List<String> calls = <String>[];
    final Completer<DownloadTask> done = Completer<DownloadTask>();
    final DownloadEngine ytEngine = DownloadEngine(
      repository: repository,
      paths: AppPaths(downloadRootOverride: tempRoot.path),
      onCompleted: (DownloadTask task) async {
        if (!done.isCompleted) {
          done.complete(task);
        }
      },
      ytdlpDownload: (String url, String directory, {bool audioOnly = false, bool playlist = false, String? taskId}) async {
        calls.add('$url|$audioOnly|$directory');
        final File file = File('$directory/talk.mp4');
        await file.writeAsBytes(<int>[1, 2, 3, 4, 5]);
        return YtdlpRunResult(exitCode: 0, path: file.path, output: 'done');
      },
    );
    addTearDown(ytEngine.dispose);
    await repository.upsert(DownloadTask(
      id: 'dl_yt',
      url: 'https://www.youtube.com/watch?v=abc123',
      title: 'talk',
      status: DownloadStatus.queued,
      container: 'mp4',
      providerId: 'youtube',
      createdAt: DateTime.now(),
    ));

    await ytEngine.pump();
    final DownloadTask finished = await done.future.timeout(const Duration(seconds: 15));

    expect(calls.length, 1);
    expect(calls.first, contains('watch?v=abc123'));
    expect(calls.first.split('|')[1], 'false');
    expect(finished.status, DownloadStatus.completed);
    expect(finished.filePath, endsWith('talk.mp4'));
    expect(finished.bytesDownloaded, 5);

    // The row, not the callback: a finished yt-dlp download used to stay
    // "running, 0%" in the database while the file sat on disk.
    final DownloadTask? stored = await repository.byId('dl_yt');
    expect(stored!.status, DownloadStatus.completed);
    expect(stored.bytesDownloaded, 5);
    expect(stored.filePath, endsWith('talk.mp4'));
    expect(File(stored.filePath!).existsSync(), isTrue);
  });

  test('a refused YouTube video fails with the real reason, in Arabic', () async {
    final Completer<DownloadTask> failedTask = Completer<DownloadTask>();
    final DownloadEngine ytEngine = DownloadEngine(
      repository: repository,
      paths: AppPaths(downloadRootOverride: tempRoot.path),
      onFailed: (DownloadTask task) {
        if (!failedTask.isCompleted) {
          failedTask.complete(task);
        }
      },
      ytdlpDownload: (String url, String directory, {bool audioOnly = false, bool playlist = false, String? taskId}) async =>
          const YtdlpRunResult(
        exitCode: 1,
        path: '',
        error: 'ERROR: [youtube] abc: Sign in to confirm you are not a bot.',
      ),
    );
    addTearDown(ytEngine.dispose);
    await repository.upsert(DownloadTask(
      id: 'dl_yt_blocked',
      url: 'https://www.youtube.com/watch?v=abc123',
      title: 'blocked',
      status: DownloadStatus.queued,
      container: 'mp4',
      providerId: 'youtube',
      createdAt: DateTime.now(),
    ));

    await ytEngine.pump();
    final DownloadTask failed = await failedTask.future.timeout(const Duration(seconds: 15));

    expect(failed.status, DownloadStatus.failed);
    expect(failed.errorMessage, isNotNull);
    // The row keeps yt-dlp's own words, verbatim; the Arabic sentence the
    // person reads is produced from them at display time.
    expect(failed.errorMessage, contains('Sign in to confirm'));
    expect(ErrorText.friendly(failed.errorMessage!), contains('يوتيوب'));
  });


  test('a file the server already has in full finishes instead of looping on 416', () async {
    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) async {
      // Every range request is refused: the bytes on disk are the whole file.
      request.response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      await request.response.close();
    });
    final Directory videos = Directory('${tempRoot.path}/Videos')..createSync(recursive: true);
    final File file = File('${videos.path}/clip done.mp4');
    await file.writeAsBytes(payload);

    await repository.upsert(DownloadTask(
      id: 'dl_full',
      url: 'http://127.0.0.1:${server.port}/file.bin',
      title: 'clip done',
      status: DownloadStatus.queued,
      container: 'mp4',
      totalBytes: payload.length,
      bytesDownloaded: payload.length,
      supportsResume: true,
      filePath: file.path,
      createdAt: DateTime.now(),
    ));

    await engine.pump();
    final Stopwatch watch = Stopwatch()..start();
    DownloadTask? task;
    while (watch.elapsed < const Duration(seconds: 20)) {
      task = await repository.byId('dl_full');
      if (task != null && task.status.isFinished) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    expect(task!.status, DownloadStatus.completed, reason: '416 means we already have it');
    expect(task.checksum, expectedHash, reason: 'the digest covers the file on disk');
    await server.close(force: true);
  });

  test('a task deleted while it runs does not come back as completed', () async {
    final List<int> big = List<int>.generate(4 * 1024 * 1024, (int i) => i % 251);
    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) async {
      request.response.statusCode = HttpStatus.ok;
      request.response.contentLength = big.length;
      for (int offset = 0; offset < big.length; offset += 64 * 1024) {
        request.response.add(big.sublist(offset, (offset + 64 * 1024).clamp(0, big.length)));
        await request.response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      await request.response.close();
    });

    await repository.upsert(DownloadTask(
      id: 'dl_removed',
      url: 'http://127.0.0.1:${server.port}/file.bin',
      title: 'clip removed',
      status: DownloadStatus.queued,
      container: 'mp4',
      createdAt: DateTime.now(),
    ));

    await engine.pump();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await engine.remove('dl_removed');
    await Future<void>.delayed(const Duration(seconds: 3));

    expect(await repository.byId('dl_removed'), isNull,
        reason: 'a deleted task must not be written back when its bytes finish');
    // Stop the engine before the test closes the database underneath it.
    await engine.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await server.close(force: true);
  });

  test('an HLS download counts bytes, not segments, and never claims to resume', () async {
    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final List<int> first = List<int>.generate(1000, (int i) => i % 251);
    final List<int> second = List<int>.generate(500, (int i) => i % 251);
    server.listen((HttpRequest request) async {
      final String path = request.uri.path;
      if (path.endsWith('.m3u8')) {
        request.response.headers.contentType = ContentType.parse('application/vnd.apple.mpegurl');
        request.response.write('#EXTM3U\n#EXTINF:1,\nseg0.ts\n#EXTINF:1,\nseg1.ts\n');
        await request.response.close();
        return;
      }
      final List<int> body = path.endsWith('seg0.ts') ? first : second;
      request.response.headers.contentType = ContentType.binary;
      request.response.add(body);
      await request.response.close();
    });

    await repository.upsert(DownloadTask(
      id: 'dl_hls',
      url: 'http://127.0.0.1:${server.port}/list.m3u8',
      title: 'hls clip',
      status: DownloadStatus.queued,
      container: 'ts',
      createdAt: DateTime.now(),
    ));

    await engine.pump();
    final Stopwatch watch = Stopwatch()..start();
    DownloadTask? task;
    while (watch.elapsed < const Duration(seconds: 20)) {
      task = await repository.byId('dl_hls');
      if (task != null && task.status.isFinished) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    expect(task!.status, DownloadStatus.completed);
    expect(task.bytesDownloaded, first.length + second.length,
        reason: 'the counter is bytes on disk, not the number of segments');
    expect(task.supportsResume, isFalse, reason: 'a playlist cannot be resumed by byte');
    expect(task.totalBytes, task.bytesDownloaded);
    await server.close(force: true);
  });
}
