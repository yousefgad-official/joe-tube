import 'package:flutter/foundation.dart';

import '../../app_services.dart';
import '../../core/utils/id_generator.dart';
import '../../core/utils/logger.dart';
import '../../domain/entities/download_task.dart';
import '../../domain/entities/media_format.dart';
import '../../domain/entities/source_analysis.dart';

/// Download queue state for the UI. The engine does the work; this provider
/// keeps the screen in sync and records what the user picked.
class DownloadProvider extends ChangeNotifier {
  DownloadProvider(this._services) {
    _services.downloadEngine.onChanged = _onTaskChanged;
    _services.downloadEngine.onFailed = _onTaskFailed;
  }

  final AppServices _services;

  List<DownloadTask> _tasks = <DownloadTask>[];
  SourceAnalysis? _analysis;
  bool _analyzing = false;
  String? _analyzeError;
  String _lastLink = '';
  final Set<String> _notifiedCompletions = <String>{};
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

  Future<void> load() async {
    try {
      _tasks = await _services.downloadRepository.all();
      _loaded = true;
      notifyListeners();
    } catch (error) {
      AppLogger.instance.error('Could not load downloads', error);
    }
  }

  Future<SourceAnalysis> analyze(String link) async {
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
  }) async {
    if (!analysis.isDownloadPermitted) {
      return null;
    }
    final String url = format.url ?? analysis.url;
    if (await _services.downloadRepository.existsCompletedForUrl(url)) {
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
    if (task.status == DownloadStatus.completed && _notifiedCompletions.add(task.id)) {
      _services.notificationService.downloadFinished(task.title, path: task.filePath);
    }
  }

  void _onTaskFailed(DownloadTask task) {
    _services.notificationService.downloadFailed(task.title, task.errorMessage ?? 'error');
  }
}
