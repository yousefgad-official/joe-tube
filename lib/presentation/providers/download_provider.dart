import 'package:flutter/foundation.dart';

import '../../app_services.dart';
import '../../core/filter/content_filter.dart';
import '../../core/localization/app_locale.dart';
import '../../core/utils/logger.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/id_generator.dart';
import '../../core/utils/logger.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/download_task.dart';
import '../../domain/entities/media_format.dart';
import '../../domain/entities/quick_download_result.dart';
import '../../domain/entities/source_analysis.dart';

/// Download queue state for the UI. The engine does the work; this provider
/// keeps the screen in sync and records what the user picked.
class DownloadProvider extends ChangeNotifier {
  /// The task a notification tap asked for, so the list can point at it
  /// instead of dropping the user at the top of a long queue.
  String? focusTaskId;

  void focusTask(String id) {
    focusTaskId = id;
    notifyListeners();
  }

  void clearFocus() {
    if (focusTaskId == null) {
      return;
    }
    focusTaskId = null;
    notifyListeners();
  }

  DownloadProvider(this._services) {
    _services.downloadEngine.onChanged = _onTaskChanged;
    _services.downloadEngine.onFailed = _onTaskFailed;
    _services.downloadNotifications.onPauseAll = pauseAll;
  }

  final AppServices _services;

  List<DownloadTask> _tasks = <DownloadTask>[];
  SourceAnalysis? _analysis;
  bool _analyzing = false;
  String? _analyzeError;
  String _lastLink = '';
  final Set<String> _notifiedCompletions = <String>{};
  final Set<String> _quickBusy = <String>{};
  bool _loaded = false;

  List<DownloadTask> get tasks => List<DownloadTask>.unmodifiable(_tasks);

  SourceAnalysis? get analysis => _analysis;

  bool get analyzing => _analyzing;

  String? get analyzeError => _analyzeError;

  String get lastLink => _lastLink;

  bool get loaded => _loaded;

  List<DownloadTask> get active =>
      _tasks.where((DownloadTask t) => t.status.isActive || t.status == DownloadStatus.queued).toList(growable: false);

  List<DownloadTask> get completed =>
      _tasks.where((DownloadTask t) => t.status == DownloadStatus.completed).toList(growable: false);

  List<DownloadTask> get failed =>
      _tasks.where((DownloadTask t) => t.status == DownloadStatus.failed).toList(growable: false);

  List<DownloadTask> get paused =>
      _tasks.where((DownloadTask t) => t.status == DownloadStatus.paused).toList(growable: false);

  int get totalBytes => _tasks
      .where((DownloadTask t) => t.status == DownloadStatus.completed)
      .fold<int>(0, (int sum, DownloadTask t) => sum + t.bytesDownloaded);

  double get currentSpeed =>
      active.fold<double>(0, (double sum, DownloadTask t) => sum + (t.status.isActive ? t.speedBps : 0));

  /// Why the queue could not be read, when it could not be. An empty list that
  /// is really a failure is a lie the dashboard told: it showed 0/0/0 and
  /// "no downloads" over a database that never opened.
  String? _loadError;

  String? get loadError => _loadError;

  String? _loadErrorDetails;

  /// The raw text behind [loadError], for the details control.
  String? get loadErrorDetails => _loadErrorDetails;

  Future<void> load() async {
    try {
      _tasks = await _services.downloadRepository.all();
      _loadError = null;
      _loaded = true;
      notifyListeners();
    } catch (error) {
      AppLogger.instance.error('Could not load downloads', error);
      _loadError = ErrorText.friendly(error);
      _loadErrorDetails = '$error';
      notifyListeners();
    }
  }

  Future<SourceAnalysis> analyze(String link) async {
    // A blocked host never reaches the resolver: refusing before the network
    // call is both faster and honest, and it says why.
    await ContentFilter.instance.load();
    if (ContentFilter.instance.isBlockedUrl(link)) {
      AppLogger.instance.info('FILTER blocked link host=${Uri.tryParse(link.trim())?.host ?? ''}');
      _analyzing = false;
      _analyzeError = AppLocale.t('msg.blockedContent');
      final SourceAnalysis refused = SourceAnalysis.unsupported(link, 'msg.blockedContent');
      _analysis = refused;
      notifyListeners();
      return refused;
    }
    _lastLink = link;
    _analyzing = true;
    _analyzeError = null;
    _analysis = null;
    notifyListeners();
    try {
      final SourceAnalysis result = await _services.sourceResolver.analyze(link);
      _analysis = result;
      return result;
    } catch (error) {
      _analyzeError = '$error';
      AppLogger.instance.error('Link analysis failed', error);
      final SourceAnalysis fallback = SourceAnalysis.unsupported(link, 'msg.invalidUrl');
      _analysis = fallback;
      return fallback;
    } finally {
      _analyzing = false;
      notifyListeners();
    }
  }

  void clearAnalysis() {
    _analysis = null;
    _analyzeError = null;
    notifyListeners();
  }

  Future<DownloadTask?> enqueue({
    required SourceAnalysis analysis,
    required MediaFormat format,
    String? playlistName,
    String? titleOverride,
    bool force = false,
  }) async {
    if (!analysis.isDownloadPermitted) {
      return null;
    }
    final String url = format.url ?? analysis.url;
    // "Download it again" is a real request: only the one-tap path treats an
    // existing file as an answer.
    if (!force && await _services.downloadRepository.existsCompletedForUrl(url)) {
      AppLogger.instance.info('Duplicate download skipped for $url');
      return null;
    }
    final DownloadTask task = DownloadTask(
      id: IdGenerator.next('dl'),
      url: url,
      title: titleOverride ?? analysis.title ?? 'download',
      status: DownloadStatus.queued,
      container: format.container,
      qualityLabel: format.isAudioOnly ? format.label : format.resolutionLabel,
      isAudioOnly: format.isAudioOnly,
      totalBytes: format.sizeBytes,
      supportsResume: analysis.supportsResume,
      providerId: analysis.providerId,
      sourceLabel: analysis.author,
      thumbnailUrl: analysis.thumbnailUrl,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      mediaId: null,
    );
    await _services.downloadRepository.upsert(task);
    _tasks = await _services.downloadRepository.all();
    notifyListeners();
    await _services.downloadEngine.pump();
    return task;
  }

  /// The row's own download button. No analysis screen and no quality sheet:
  /// the default quality is picked here, so one tap starts the file.
  ///
  /// The answer says what happened, because "already downloaded" and "it failed"
  /// are different things and used to be told apart by a null.
  /// Why the last one-tap download failed, in the words a person can read.
  /// A button that says only "it failed" sends people looking for a problem
  /// with no way to tell what it was.
  String? _lastQuickError;

  /// The raw text behind [lastQuickError]: the only thing that tells a refused
  /// link apart from a link with no formats, and what support needs.
  String? _lastQuickErrorDetails;

  String? get lastQuickError => _lastQuickError;

  String? get lastQuickErrorDetails => _lastQuickErrorDetails;

  Future<QuickDownloadResult> quickDownload({
    required String url,
    String? title,
    bool audioOnly = false,
  }) async {
    _lastQuickError = null;
    _lastQuickErrorDetails = null;
    if (_quickBusy.contains(url)) {
      return QuickDownloadResult.busy;
    }
    _quickBusy.add(url);
    _quickCancelled.remove(url);
    notifyListeners();
    try {
      final SourceAnalysis analysis = await _services.sourceResolver.analyze(url);
      // Stopping the queue while a link is being resolved cannot abort the
      // extract, but it must not queue the file afterwards either.
      if (_quickCancelled.remove(url)) {
        return QuickDownloadResult.cancelled;
      }
      final AppSettings settings = await _services.settingsRepository.load();
      final MediaFormat? format = defaultFormatFor(
        analysis,
        audioOnly: audioOnly || settings.defaultVideoQuality == audioQualityKey,
        preferredHeight: int.tryParse(settings.defaultVideoQuality.replaceAll('p', '')),
      );
      if (format == null) {
        _lastQuickError = AppLocale.t('downloads.noFormatForLink');
        _lastQuickErrorDetails = <String>[
          if (analysis.detail != null && analysis.detail!.isNotEmpty) analysis.detail!,
          if (analysis.messageKey != null) analysis.messageKey!,
          'provider: ${analysis.providerId}',
        ].join('\n');
        return QuickDownloadResult.failed;
      }
      if (await _services.downloadRepository.existsCompletedForUrl(format.url ?? analysis.url)) {
        return QuickDownloadResult.alreadyDownloaded;
      }
      final DownloadTask? task =
          await enqueue(analysis: analysis, format: format, titleOverride: title);
      if (task == null) {
        _lastQuickError ??= AppLocale.t('downloads.quickFailed');
        _lastQuickErrorDetails ??= 'the queue returned no task for $url';
      }
      return task == null ? QuickDownloadResult.failed : QuickDownloadResult.started;
    } catch (error) {
      AppLogger.instance.error('Quick download failed', error);
      _lastQuickError = ErrorText.friendly(error);
      _lastQuickErrorDetails = '$error';
      return QuickDownloadResult.failed;
    } finally {
      _quickBusy.remove(url);
      notifyListeners();
    }
  }

  /// True while a row's link is still being resolved, so the button can show a
  /// spinner instead of looking dead.
  bool isPreparing(String url) => _quickBusy.contains(url);

  /// Links the user stopped while they were still being resolved. A stopped
  /// link is never queued, so the queue really stops where the user said.
  final Set<String> _quickCancelled = <String>{};

  void cancelPreparing(String url) {
    if (_quickBusy.contains(url)) {
      _quickCancelled.add(url);
    }
    notifyListeners();
  }

  /// The newest task for a link, so a row can show its progress and its cancel.
  DownloadTask? taskForUrl(String url) {
    for (final DownloadTask task in _tasks) {
      if (task.url == url && !task.status.isFinished) {
        return task;
      }
    }
    return null;
  }

  /// The quality a one-tap download takes: the best video the source really
  /// offers up to 1080p, or the best audio for an audio row. 4K is skipped on
  /// purpose: on a Redmi 10C it is several gigabytes and does not play smoothly.
  /// The value the quality sheet stores when the user says "this is my
  /// default": a height for video, or [audioQualityKey] for audio only.
  static String qualityKeyFor(MediaFormat format) {
    if (format.isAudioOnly) {
      return audioQualityKey;
    }
    final int? height = format.height;
    return height == null ? 'best' : '${height}p';
  }

  static const String audioQualityKey = 'audio';

  static MediaFormat? defaultFormatFor(
    SourceAnalysis analysis, {
    bool audioOnly = false,
    int? preferredHeight,
  }) {
    if (analysis.formats.isEmpty) {
      return null;
    }
    final List<MediaFormat> pool = audioOnly
        ? (analysis.audioFormats.isEmpty ? analysis.formats : analysis.audioFormats)
        : (analysis.videoFormats.isEmpty ? analysis.formats : analysis.videoFormats);
    final List<MediaFormat> sorted = List<MediaFormat>.of(pool)
      ..sort((MediaFormat a, MediaFormat b) {
        final int byHeight = (b.height ?? 0).compareTo(a.height ?? 0);
        if (byHeight != 0) {
          return byHeight;
        }
        return (b.bitrateKbps ?? 0).compareTo(a.bitrateKbps ?? 0);
      });
    final int cap = preferredHeight ?? 1080;
    for (final MediaFormat format in sorted) {
      if (format.height == null || format.height! <= cap) {
        return format;
      }
    }
    return sorted.first;
  }

  /// The notification's "pause all": stop spending data now, keep every byte
  /// already on disk so each task can resume where it stopped.
  Future<void> pauseAll() async {
    for (final DownloadTask task in active) {
      await pause(task.id);
    }
    await _services.downloadNotifications.update(const <DownloadTask>[], force: true);
  }

  Future<void> pause(String id) async {
    await _services.downloadEngine.pause(id);
    await _refreshOne(id);
  }

  Future<void> resume(String id) async {
    await _services.downloadEngine.resume(id);
    await _refreshOne(id);
  }

  Future<void> cancel(String id) async {
    await _services.downloadEngine.cancel(id);
    await _refreshOne(id);
  }

  Future<void> retry(String id) async {
    await _services.downloadEngine.retry(id);
    await _refreshOne(id);
  }

  Future<void> remove(String id) async {
    await _services.downloadEngine.remove(id);
    // The notification belongs to the row that just went away.
    await _services.notificationService.cancel(id);
    _tasks = _tasks.where((DownloadTask t) => t.id != id).toList(growable: false);
    notifyListeners();
  }

  Future<void> clearCompleted() async {
    await _services.downloadRepository.clearFinished();
    await load();
  }

  Future<void> _refreshOne(String id) async {
    final DownloadTask? task = await _services.downloadRepository.byId(id);
    if (task == null) {
      return;
    }
    _replace(task);
  }

  void _replace(DownloadTask task) {
    final int index = _tasks.indexWhere((DownloadTask t) => t.id == task.id);
    if (index >= 0) {
      _tasks[index] = task;
    } else {
      _tasks.insert(0, task);
    }
    notifyListeners();
  }

  void _onTaskChanged(DownloadTask task) {
    _replace(task);
    // One notification per running file, kept alive by the foreground service.
    _services.downloadNotifications.update(active, force: active.isEmpty);
    if (task.status == DownloadStatus.completed && _notifiedCompletions.add(task.id)) {
      _services.notificationService.downloadFinished(task.title, path: task.filePath, taskId: task.id);
    }
  }

  void _onTaskFailed(DownloadTask task) {
    _services.notificationService.downloadFailed(
      task.title,
      ErrorText.friendly(task.errorMessage ?? 'error'),
      taskId: task.id,
    );
  }
}
