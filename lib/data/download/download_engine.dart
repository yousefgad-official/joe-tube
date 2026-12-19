import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:convert/convert.dart';
import 'package:crypto/crypto.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/logger.dart';
import '../../domain/entities/download_task.dart';
import '../../domain/repositories/download_repository.dart';
import '../platform/app_paths.dart';
import 'download_file_organizer.dart';

typedef DownloadTaskCallback = void Function(DownloadTask task);

/// A yt-dlp download, injected so the engine stays testable without a Python
/// runtime. Returns the path yt-dlp wrote.
typedef YtdlpDownload = Future<YtdlpRunResult> Function(
  String url,
  String directory, {
  bool audioOnly,
  bool playlist,
  String? taskId,
});

/// Stops the yt-dlp process itself, not just the row that shows it. Returns
/// whether a running process was actually killed.
typedef YtdlpCancel = Future<bool> Function(String taskId);

/// What yt-dlp reported: exit code, the file it wrote, its output and its error.
class YtdlpRunResult {
  const YtdlpRunResult({
    required this.exitCode,
    required this.path,
    this.output = '',
    this.error = '',
    this.publicPath = '',
  });

  final int exitCode;
  final String path;
  final String output;
  final String error;

  /// Where the same file was published outside the app's private folder, when
  /// the platform could copy it. Empty means the copy did not happen.
  final String publicPath;

  bool get succeeded => exitCode == 0 && path.isNotEmpty;
}

/// A yt-dlp failure with the tool's own words, so the task can say why.
class YtdlpDownloadException implements Exception {
  const YtdlpDownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Streaming download queue.
///
/// Files are written to disk as they arrive (never held in memory), progress is
/// persisted so a restart can resume, and the engine respects a concurrency
/// limit, a speed cap and pause/cancel requests.
class DownloadEngine {
  DownloadEngine({
    required DownloadRepository repository,
    required AppPaths paths,
    this.onChanged,
    this.onCompleted,
    this.onFailed,
    int maxConcurrent = AppConstants.maxConcurrentDownloadsDefault,
    int speedLimitKbps = 0,
    bool wifiOnly = false,
    Future<bool?> Function()? isMetered,
    HttpClient Function()? clientFactory,
    YtdlpDownload? ytdlpDownload,
    YtdlpCancel? ytdlpCancel,
  })  : _repository = repository,
        _wifiOnly = wifiOnly,
        _isMetered = isMetered,
        _organizer = DownloadFileOrganizer(paths),
        _maxConcurrent = maxConcurrent.clamp(1, AppConstants.maxConcurrentDownloadsLimit),
        _speedLimitKbps = speedLimitKbps,
        _clientFactory = clientFactory ?? _defaultClient,
        _ytdlpDownload = ytdlpDownload,
        _ytdlpCancel = ytdlpCancel;

  final DownloadRepository _repository;
  final DownloadFileOrganizer _organizer;
  final HttpClient Function() _clientFactory;
  final YtdlpDownload? _ytdlpDownload;
  final YtdlpCancel? _ytdlpCancel;

  DownloadTaskCallback? onChanged;
  Future<void> Function(DownloadTask task)? onCompleted;
  DownloadTaskCallback? onFailed;

  int _maxConcurrent;
  int _speedLimitKbps;
  bool _wifiOnly;
  bool _downloadPlaylists = false;
  final Future<bool?> Function()? _isMetered;
  bool _pumpAgain = false;
  Timer? _wifiTimer;
  final Set<String> _heldForWifi = <String>{};
  final Set<String> _forcedByUser = <String>{};

  int get maxConcurrent => _maxConcurrent;
  int get speedLimitKbps => _speedLimitKbps;
  bool _disposed = false;
  bool _pumping = false;

  final Map<String, DownloadTask> _running = <String, DownloadTask>{};
  final Set<String> _pauseRequests = <String>{};
  final Set<String> _cancelRequests = <String>{};
  final Map<String, DateTime> _lastPersist = <String, DateTime>{};

  static HttpClient _defaultClient() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..idleTimeout = const Duration(seconds: 30)
    ..userAgent = 'JoeTube/2.0 (Flutter; media library)';

  bool get isBusy => _running.isNotEmpty;

  List<DownloadTask> get activeTasks => _running.values.toList(growable: false);

  Future<void> initialize() async {
    await _repository.recoverInterrupted();
    await pump();
  }

  void setMaxConcurrent(int value) {
    _maxConcurrent = value.clamp(1, AppConstants.maxConcurrentDownloadsLimit);
    unawaited(pump());
  }

  void setSpeedLimitKbps(int value) {
    _speedLimitKbps = value < 0 ? 0 : value;
  }

  /// When true, a playlist link downloads the whole list instead of one video.
  void setDownloadPlaylists(bool value) {
    _downloadPlaylists = value;
  }

  void setWifiOnly(bool value) {
    _wifiOnly = value;
    unawaited(pump());
  }

  bool get wifiOnly => _wifiOnly;

  /// How many downloads are running right now.
  int get runningCount => _running.length;

  /// Codes, not sentences: the data layer says what happened and the screen
  /// says it in the user's language.
  static const String wifiHoldCode = 'wifi_waiting';
  static const String wifiUnknownCode = 'wifi_unknown';

  Future<void> pump() async {
    if (_pumping) {
      // A task queued while the loop is running must not be forgotten: the run
      // that is already going round asks again before it stops.
      _pumpAgain = true;
      return;
    }
    if (_disposed) {
      return;
    }
    _pumping = true;
    try {
      do {
        _pumpAgain = false;
        await _pumpOnce();
      } while (_pumpAgain && !_disposed);
    } finally {
      _pumping = false;
    }
  }

  Future<void> _pumpOnce() async {
    if (_wifiOnly) {
      final bool? metered = await _meteredNow();
      if (metered != false) {
        // Wi-Fi only is a promise about the user's data bill: hold the queue,
        // visibly, with the reason instead of spending their allowance. An
        // unreadable connection is held too, and says so. The loop still runs:
        // a task the user resumed by hand stays queued and must start.
        await _holdForWifi(metered == null);
        _scheduleWifiRecheck();
      } else {
        await _releaseWifiHeld();
        _cancelWifiRecheck();
      }
    }
    while (!_disposed && _running.length < _maxConcurrent) {
      final DownloadTask? next = await _repository.nextQueued();
      if (next == null) {
        break;
      }
      final DownloadTask running = next.copyWith(
        status: DownloadStatus.running,
        updatedAt: DateTime.now(),
        clearError: true,
      );
      await _repository.upsert(running);
      _running[running.id] = running;
      onChanged?.call(running);
      unawaited(_execute(running));
    }
  }

  /// Marks every queued task as waiting for Wi-Fi, with the reason on the row.
  Future<void> _holdForWifi(bool unknown) async {
    final String message = unknown ? wifiUnknownCode : wifiHoldCode;
    final List<DownloadTask> all = await _repository.all();
    for (final DownloadTask task in all) {
      if (task.status != DownloadStatus.queued) {
        continue;
      }
      // A user who pressed play on a metered connection asked for this file
      // now: the hold is for the queue, not for their explicit choice.
      if (_forcedByUser.contains(task.id)) {
        continue;
      }
      if (task.errorMessage == message) {
        // Already held with the same reason: writing it again every 20 seconds
        // would rebuild the whole list for nothing.
        _heldForWifi.add(task.id);
        continue;
      }
      final DownloadTask held = task.copyWith(
        status: DownloadStatus.paused,
        errorMessage: message,
        updatedAt: DateTime.now(),
      );
      await _repository.upsert(held);
      _heldForWifi.add(task.id);
      onChanged?.call(held);
    }
  }

  /// Puts the tasks that were only waiting for Wi-Fi back in the queue.
  Future<void> _releaseWifiHeld() async {
    final List<DownloadTask> all = await _repository.all();
    for (final DownloadTask task in all) {
      if (task.status != DownloadStatus.paused) {
        continue;
      }
      final String? message = task.errorMessage;
      if (message != wifiHoldCode && message != wifiUnknownCode) {
        continue;
      }
      final DownloadTask queued = task.copyWith(
        status: DownloadStatus.queued,
        updatedAt: DateTime.now(),
        clearError: true,
      );
      await _repository.upsert(queued);
      _heldForWifi.remove(task.id);
      onChanged?.call(queued);
    }
  }

  /// Wi-Fi coming back is not an event this engine is told about, so it looks
  /// again on a timer while anything is held.
  void _scheduleWifiRecheck() {
    if (_heldForWifi.isEmpty) {
      _cancelWifiRecheck();
      return;
    }
    _wifiTimer ??= Timer.periodic(const Duration(seconds: 20), (Timer timer) {
      if (_disposed) {
        timer.cancel();
        _wifiTimer = null;
        return;
      }
      unawaited(pump());
    });
  }

  void _cancelWifiRecheck() {
    _wifiTimer?.cancel();
    _wifiTimer = null;
  }

  /// True when metered, false when free, null when it could not be read.
  Future<bool?> _meteredNow() async {
    final Future<bool?> Function()? check = _isMetered;
    if (check == null) {
      return false;
    }
    try {
      return await check();
    } catch (error) {
      AppLogger.instance.warning('Could not read the network type: $error');
      return null;
    }
  }

  Future<void> pause(String taskId) async {
    _pauseRequests.add(taskId);
    final DownloadTask? task = await _repository.byId(taskId);
    if (task == null) {
      return;
    }
    if (!_running.containsKey(taskId)) {
      final DownloadTask paused = task.copyWith(status: DownloadStatus.paused, updatedAt: DateTime.now());
      await _repository.upsert(paused);
      onChanged?.call(paused);
    }
  }

  Future<void> resume(String taskId) async {
    // Pressing play is an explicit request: it must not be re-held for Wi-Fi a
    // moment later.
    _forcedByUser.add(taskId);
    _heldForWifi.remove(taskId);
    _pauseRequests.remove(taskId);
    _cancelRequests.remove(taskId);
    final DownloadTask? task = await _repository.byId(taskId);
    if (task == null) {
      return;
    }
    final DownloadTask queued = task.copyWith(status: DownloadStatus.queued, updatedAt: DateTime.now());
    await _repository.upsert(queued);
    onChanged?.call(queued);
    await pump();
  }

  Future<void> cancel(String taskId) async {
    // Kill the process first. Marking the row cancelled while yt-dlp keeps
    // writing bytes is worse than not cancelling at all: the user reads
    // "cancelled" and the phone keeps spending data and disk.
    final YtdlpCancel? kill = _ytdlpCancel;
    if (kill != null && _running.containsKey(taskId)) {
      try {
        await kill(taskId);
      } catch (error) {
        AppLogger.instance.warning('Could not stop the yt-dlp process for $taskId', error);
      }
    }
    _cancelRequests.add(taskId);
    final DownloadTask? task = await _repository.byId(taskId);
    if (task == null) {
      return;
    }
    if (!_running.containsKey(taskId)) {
      final DownloadTask canceled = task.copyWith(status: DownloadStatus.canceled, updatedAt: DateTime.now());
      await _repository.upsert(canceled);
      onChanged?.call(canceled);
    }
  }

  Future<void> retry(String taskId) async {
    final DownloadTask? task = await _repository.byId(taskId);
    if (task == null) {
      return;
    }
    _cancelRequests.remove(taskId);
    _pauseRequests.remove(taskId);
    final DownloadTask queued = task.copyWith(
      status: DownloadStatus.queued,
      retries: task.retries + 1,
      updatedAt: DateTime.now(),
      clearError: true,
    );
    await _repository.upsert(queued);
    onChanged?.call(queued);
    await pump();
  }

  Future<void> remove(String taskId) async {
    _cancelRequests.add(taskId);
    // Removing a task must remove what it left on disk too, or every abandoned
    // attempt leaves a fragment behind.
    final DownloadTask? task = await _repository.byId(taskId);
    final String? path = task?.filePath;
    if (path != null) {
      try {
        final File file = File(path);
        if (file.existsSync()) {
          await file.delete();
        }
      } catch (error) {
        AppLogger.instance.warning('Could not delete the file of $taskId', error);
      }
    }
    await _repository.delete(taskId);
  }

  Future<void> _execute(DownloadTask task) async {
    // The newest state this run knows about. A failure must persist that state,
    // not the snapshot from before the run, or the partial file and the bytes
    // already on disk are forgotten and the retry starts a second file.
    DownloadTask latest = task;
    try {
      final Directory dir = await _organizer.targetDirectory(task: task);
      // A task that already owns a partial file keeps writing to it, otherwise a
      // restart would silently start a second file instead of resuming.
      final String? existingPath = task.filePath;
      final File target = existingPath != null &&
              task.bytesDownloaded > 0 &&
              File(existingPath).existsSync() &&
              File(existingPath).parent.path == dir.path
          ? File(existingPath)
          : await _organizer.uniqueFile(dir, task.title, task.container);
      DownloadTask working = task.copyWith(filePath: target.path, updatedAt: DateTime.now());
      latest = working;
      await _repository.upsert(working);
      onChanged?.call(working);

      // YouTube goes through yt-dlp: it is the only path that can produce a
      // file from a watch page, and refusing it would make the app unable to
      // download the source people actually paste.
      final String? provider = working.providerId;
      final bool isYoutube =
          (provider == 'youtube' || provider == 'ytdlp') && _ytdlpDownload != null;
      final bool isHls = working.url.toLowerCase().contains('.m3u8');
      working = isYoutube
          ? await _downloadYtdlp(working, dir)
          : isHls
              ? await _downloadHls(working, target)
              : await _downloadHttp(working, target);
      if (working.status == DownloadStatus.completed) {
        working = await _finishPartial(working);
      }
      latest = working;
      if (working.status == DownloadStatus.completed) {
        // The yt-dlp path finishes inside its own call and never wrote the row,
        // so a finished download stayed "running, 0%" forever and kept the
        // notification and the foreground service alive. The finished row is
        // written here, once, for every path.
        final DownloadTask? stored = await _repository.byId(working.id);
        if (stored == null) {
          throw const _CancelledException();
        }
        await _repository.upsert(working);
        onChanged?.call(working);
      }
      if (working.status == DownloadStatus.completed && onCompleted != null) {
        await onCompleted!(working);
      }
    } on _CancelledException {
      final DownloadTask? stored = await _repository.byId(task.id);
      if (stored != null) {
        // A cancelled download leaves nothing behind: a half file in the user's
        // Downloads folder is invisible clutter they never asked for.
        final String? path = stored.filePath;
        if (path != null) {
          try {
            final File file = File(path);
            if (file.existsSync()) {
              await file.delete();
            }
          } catch (error) {
            AppLogger.instance.warning('Could not delete the cancelled file $path', error);
          }
        }
        final DownloadTask canceled = stored.copyWith(
          status: DownloadStatus.canceled,
          bytesDownloaded: 0,
          clearPath: true,
          updatedAt: DateTime.now(),
        );
        await _repository.upsert(canceled);
        onChanged?.call(canceled);
      }
    } on _PausedException {
      final DownloadTask? latest = await _repository.byId(task.id);
      if (latest != null) {
        final DownloadTask paused = latest.copyWith(status: DownloadStatus.paused, updatedAt: DateTime.now());
        await _repository.upsert(paused);
        onChanged?.call(paused);
      }
    } catch (error) {
      AppLogger.instance.error('Download failed: ${task.id}', error);
      latest = await _markPartial(latest);
      final DownloadTask failed = latest.copyWith(
        status: DownloadStatus.failed,
        errorMessage: _describe(error),
        updatedAt: DateTime.now(),
        speedBps: 0,
      );
      // A removed task stays removed, even when what it hit was a failure.
      if (await _repository.byId(failed.id) != null) {
        await _repository.upsert(failed);
        onChanged?.call(failed);
        onFailed?.call(failed);
      }
    } finally {
      _running.remove(task.id);
      _pauseRequests.remove(task.id);
      _forcedByUser.remove(task.id);
      _lastPersist.remove(task.id);
      await pump();
    }
  }

  Future<DownloadTask> _downloadHttp(DownloadTask task, File target) async {
    final HttpClient client = _clientFactory();
    try {
      final bool resume = task.supportsResume && task.bytesDownloaded > 0 && target.existsSync();
      int offset = resume ? target.lengthSync() : 0;
      if (!resume && target.existsSync()) {
        await target.delete();
      }
      final HttpClientRequest request = await client.getUrl(Uri.parse(task.url));
      if (offset > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-');
      }
      final HttpClientResponse response = await request.close();
      if (response.statusCode == 416 && offset > 0) {
        // "Range not satisfiable" on a resumed file means the file on disk is
        // already the whole thing. Completing it beats looping on the error.
        client.close(force: true);
        return await _completeFromDisk(task, target, offset);
      }
      if (response.statusCode >= 400) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final bool ranged = response.statusCode == 206;
      if (offset > 0 && !ranged) {
        offset = 0;
        if (target.existsSync()) {
          await target.delete();
        }
      }
      final int? total = _totalFrom(response, offset);
      final IOSink sink = target.openWrite(mode: offset > 0 ? FileMode.append : FileMode.write);
      final _Sha256Stream hasher = _Sha256Stream();
      if (offset > 0) {
        // A resumed download has to hash the bytes that were already on disk,
        // otherwise the stored digest covers only the second half of the file.
        _hashExistingPrefix(target, offset, hasher);
      }
      int written = offset;
      final Stopwatch window = Stopwatch()..start();
      int windowBytes = 0;
      DownloadTask current = task.copyWith(
        status: DownloadStatus.running,
        bytesDownloaded: written,
        totalBytes: total,
        supportsResume: ranged,
        updatedAt: DateTime.now(),
        clearError: true,
      );
      if (!await _persistProgress(current)) {
        throw const _CancelledException();
      }
      onChanged?.call(current);

      try {
        await for (final List<int> chunk in response) {
          if (_cancelRequests.contains(task.id)) {
            throw const _CancelledException();
          }
          if (_pauseRequests.contains(task.id)) {
            throw const _PausedException();
          }
          sink.add(chunk);
          hasher.add(chunk);
          written += chunk.length;
          windowBytes += chunk.length;

          final int limitBytesPerSecond = _speedLimitKbps * 1024;
          if (limitBytesPerSecond > 0 && windowBytes >= limitBytesPerSecond) {
            final int elapsed = window.elapsedMilliseconds;
            final int targetMs = (windowBytes / limitBytesPerSecond * 1000).round();
            if (targetMs > elapsed) {
              await sink.flush();
              await Future<void>.delayed(Duration(milliseconds: targetMs - elapsed));
            }
            window
              ..reset()
              ..start();
            windowBytes = 0;
          }

          final DateTime now = DateTime.now();
          final DateTime? last = _lastPersist[task.id];
          if (last == null || now.difference(last).inMilliseconds > 900) {
            _lastPersist[task.id] = now;
            await sink.flush();
            final double seconds = window.elapsedMilliseconds / 1000;
            final double speed = seconds > 0 ? windowBytes / seconds : 0;
            current = current.copyWith(bytesDownloaded: written, speedBps: speed, updatedAt: now);
            if (!await _persistProgress(current)) {
              throw const _CancelledException();
            }
            onChanged?.call(current);
          }
        }
      } finally {
        await sink.flush();
        await sink.close();
      }

      final String digest = hasher.close();
      if (total != null && written < total) {
        throw const FileSystemException('Download stopped before the end of the file');
      }
      final DownloadTask completed = current.copyWith(
        status: DownloadStatus.completed,
        bytesDownloaded: written,
        totalBytes: total ?? written,
        checksum: digest,
        completedAt: DateTime.now(),
        updatedAt: DateTime.now(),
        speedBps: 0,
      );
      // The user can delete a task while its bytes are still arriving. Writing
      // the finished row back would resurrect it as "completed", so the row is
      // checked first and the file removed when it is gone.
      final DownloadTask? stored = await _repository.byId(completed.id);
      if (stored == null) {
        try {
          if (target.existsSync()) {
            await target.delete();
          }
        } catch (error) {
          AppLogger.instance.warning('Could not delete the file of a removed task', error);
        }
        throw const _CancelledException();
      }
      await _repository.upsert(completed);
      onChanged?.call(completed);
      return completed;
    } finally {
      client.close(force: true);
    }
  }

  /// A resumed file whose range the server refuses is already complete: hash
  /// what is on disk, mark the task done and move it to its final name.
  Future<DownloadTask> _completeFromDisk(DownloadTask task, File target, int size) async {
    final String digest = await _sha256Of(target);
    final DownloadTask completed = task.copyWith(
      status: DownloadStatus.completed,
      bytesDownloaded: size,
      totalBytes: size,
      checksum: digest,
      completedAt: DateTime.now(),
      updatedAt: DateTime.now(),
      speedBps: 0,
      clearError: true,
    );
    final DownloadTask? stored = await _repository.byId(completed.id);
    if (stored == null) {
      throw const _CancelledException();
    }
    await _repository.upsert(completed);
    onChanged?.call(completed);
    return completed;
  }

  /// Writes progress only while the row is still there.
  ///
  /// A delete and a progress write can cross: the delete removes the row and the
  /// write puts it back, and the finished download then sees a stored row and
  /// marks it completed - a task the user deleted comes back, pointing at a file
  /// that was deleted with it. Every write inside a running download goes
  /// through here.
  Future<bool> _persistProgress(DownloadTask task) async {
    if (_cancelRequests.contains(task.id)) {
      return false;
    }
    final DownloadTask? stored = await _repository.byId(task.id);
    if (stored == null) {
      return false;
    }
    await _repository.upsert(task);
    return true;
  }

  Future<String> _sha256Of(File file) async {
    final _Sha256Stream hasher = _Sha256Stream();
    await for (final List<int> chunk in file.openRead()) {
      hasher.add(chunk);
    }
    return hasher.close();
  }

  /// Renames a half file to `name.ext.part`, so a fragment never sits in the
  /// Downloads folder looking like a finished video. The task keeps pointing at
  /// it, so a retry still resumes instead of starting over.
  Future<DownloadTask> _markPartial(DownloadTask task) async {
    final String? path = task.filePath;
    if (path == null || path.endsWith('.part')) {
      return task;
    }
    try {
      final File file = File(path);
      if (!file.existsSync()) {
        return task;
      }
      final String renamed = '$path.part';
      await file.rename(renamed);
      return task.copyWith(filePath: renamed);
    } catch (error) {
      AppLogger.instance.warning('Could not rename the partial file $path', error);
      return task;
    }
  }

  /// Gives a finished file its real name back after a resume from `name.ext.part`.
  Future<DownloadTask> _finishPartial(DownloadTask task) async {
    final String? path = task.filePath;
    if (path == null || !path.endsWith('.part')) {
      return task;
    }
    final String finalPath = path.substring(0, path.length - '.part'.length);
    try {
      final File file = File(path);
      if (!file.existsSync()) {
        return task;
      }
      final File target = File(finalPath);
      if (target.existsSync()) {
        await target.delete();
      }
      await file.rename(finalPath);
      return task.copyWith(filePath: finalPath);
    } catch (error) {
      AppLogger.instance.warning('Could not restore the finished name $path', error);
      return task;
    }
  }

  /// Feeds the first [length] bytes of an existing partial file into [hasher].
  static void _hashExistingPrefix(File file, int length, _Sha256Stream hasher) {
    final RandomAccessFile handle = file.openSync();
    try {
      const int chunkSize = 1 << 20;
      int remaining = length;
      while (remaining > 0) {
        final List<int> chunk = handle.readSync(remaining > chunkSize ? chunkSize : remaining);
        if (chunk.isEmpty) {
          break;
        }
        hasher.add(chunk);
        remaining -= chunk.length;
      }
    } finally {
      handle.closeSync();
    }
  }

  Future<DownloadTask> _downloadHls(DownloadTask task, File target) async {
    final HttpClient client = _clientFactory();
    try {
      final String playlistBody = await _getString(client, task.url);
      final List<String> segmentUrls = _segments(playlistBody, task.url);
      if (segmentUrls.isEmpty) {
        throw const FormatException('The playlist has no segments');
      }
      // A playlist is a list of separate files, so there is no byte offset to
      // resume from: the task says so instead of pretending, and a restart
      // writes the file again from the first segment.
      if (task.bytesDownloaded > 0 && target.existsSync()) {
        await target.delete();
      }
      final IOSink sink = target.openWrite(mode: FileMode.write);
      int written = 0;
      int segments = 0;
      final _Sha256Stream hasher = _Sha256Stream();
      try {
        for (final String segment in segmentUrls) {
          if (_cancelRequests.contains(task.id)) {
            throw const _CancelledException();
          }
          if (_pauseRequests.contains(task.id)) {
            throw const _PausedException();
          }
          final List<int> bytes = await _getBytes(client, segment);
          sink.add(bytes);
          hasher.add(bytes);
          written += bytes.length;
          segments++;
          final DownloadTask current = task.copyWith(
            status: DownloadStatus.running,
            bytesDownloaded: written,
            // The playlist does not say how large the whole thing is, so the
            // counter stays unknown instead of reporting a segment count as if
            // it were bytes.
            totalBytes: 0,
            supportsResume: false,
            updatedAt: DateTime.now(),
          );
          await _repository.upsert(current);
          onChanged?.call(current);
        }
      } finally {
        await sink.flush();
        await sink.close();
      }
      final String digest = hasher.close();
      AppLogger.instance.info('HLS finished: $segments segments, $written bytes');
      final int size = target.existsSync() ? target.lengthSync() : 0;
      final DownloadTask completed = task.copyWith(
        status: DownloadStatus.completed,
        bytesDownloaded: size,
        totalBytes: size,
        checksum: digest,
        completedAt: DateTime.now(),
        updatedAt: DateTime.now(),
        speedBps: 0,
      );
      await _repository.upsert(completed);
      onChanged?.call(completed);
      return completed;
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _getString(HttpClient client, String url) async {
    final HttpClientResponse response = await (await client.getUrl(Uri.parse(url))).close();
    if (response.statusCode >= 400) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    return response.transform(utf8.decoder).join();
  }

  Future<List<int>> _getBytes(HttpClient client, String url) async {
    final HttpClientResponse response = await (await client.getUrl(Uri.parse(url))).close();
    if (response.statusCode >= 400) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    final List<int> bytes = <int>[];
    await for (final List<int> chunk in response) {
      bytes.addAll(chunk);
    }
    return bytes;
  }

  List<String> _segments(String body, String baseUrl) {
    final List<String> out = <String>[];
    final Uri base = Uri.parse(baseUrl);
    for (final String raw in body.split('\n')) {
      final String line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) {
        continue;
      }
      out.add(base.resolve(line).toString());
    }
    return out;
  }

  int? _totalFrom(HttpClientResponse response, int offset) {
    final String? contentRange = response.headers.value('content-range');
    if (contentRange != null && contentRange.contains('/')) {
      final String total = contentRange.split('/').last.trim();
      final int? parsed = int.tryParse(total);
      if (parsed != null) {
        return parsed;
      }
    }
    if (response.contentLength > 0) {
      return offset + response.contentLength;
    }
    return null;
  }

  Future<DownloadTask> _downloadYtdlp(DownloadTask task, Directory dir) async {
    final YtdlpDownload? download = _ytdlpDownload;
    if (download == null) {
      throw const YtdlpDownloadException('yt-dlp is not available on this device');
    }
    final YtdlpRunResult result;
    try {
      result = await download(
        task.url,
        dir.path,
        audioOnly: task.isAudioOnly,
        playlist: _downloadPlaylists,
        taskId: task.id,
      );
    } catch (error) {
      // Killing the process ends the call with an error. A cancel is not a
      // failure: the row must say cancelled, or the user reads "failed" for
      // something they asked to stop.
      if (_cancelRequests.remove(task.id)) {
        throw const _CancelledException();
      }
      rethrow;
    }
    if (_cancelRequests.remove(task.id)) {
      throw const _CancelledException();
    }
    if (!result.succeeded) {
      final String reason = result.error.trim().isNotEmpty ? result.error.trim() : result.output.trim();
      throw YtdlpDownloadException(reason.isEmpty ? 'yt-dlp exited with ${result.exitCode}' : reason);
    }
    final File file = File(result.path);
    final int size = file.existsSync() ? file.lengthSync() : 0;
    return task.copyWith(
      status: DownloadStatus.completed,
      filePath: result.path,
      publicPath: result.publicPath.isEmpty ? null : result.publicPath,
      bytesDownloaded: size,
      totalBytes: size,
      speedBps: 0,
      updatedAt: DateTime.now(),
      completedAt: DateTime.now(),
    );
  }

  String _describe(Object error) {
    if (error is YtdlpDownloadException) {
      // The raw reason is what tells the user (and us) whether YouTube refused
      // the request or the file was bad. The row translates it for display and
      // keeps the raw text behind the details.
      return error.message;
    }
    if (error is SocketException) {
      return 'Network error: ${error.message}';
    }
    if (error is HttpException) {
      return error.message;
    }
    if (error is FileSystemException) {
      return 'File error: ${error.message}';
    }
    return error.toString();
  }

  Future<void> dispose() async {
    _disposed = true;
    _cancelWifiRecheck();
    for (final String id in _running.keys) {
      _cancelRequests.add(id);
    }
  }
}

class _Sha256Stream {
  _Sha256Stream() {
    _sink = AccumulatorSink<Digest>();
    _hasher = sha256.startChunkedConversion(_sink);
  }

  late final AccumulatorSink<Digest> _sink;
  late final ByteConversionSink _hasher;

  void add(List<int> bytes) => _hasher.add(bytes);

  String close() {
    _hasher.close();
    final Digest? digest = _sink.events.isEmpty ? null : _sink.events.last;
    return digest?.toString() ?? '';
  }
}

class _CancelledException implements Exception {
  const _CancelledException();
}

class _PausedException implements Exception {
  const _PausedException();
}
