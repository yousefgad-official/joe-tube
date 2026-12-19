import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart' as audio_service;
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_services.dart';
import '../../core/localization/app_locale.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/logger.dart';
import '../../data/audio/equalizer.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/playback_queue.dart';
import 'library_provider.dart';
import 'settings_provider.dart';

/// One provider for both engines: `video_player` for video surfaces and
/// `just_audio` for audio (with background playback and lock-screen controls on
/// Android). Queue logic lives in [PlaybackQueue] so it can be unit tested.
class PlayerProvider extends ChangeNotifier {
  /// [desktop] exists so a test can act like the desktop it is describing: on a
  /// Linux test runner `Platform.isLinux` would otherwise make every test take
  /// the system-player branch by accident.
  PlayerProvider(AppServices services, this._library, this._settings, {bool? desktop})
      : _desktop = desktop ?? (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  final bool _desktop;
  final LibraryProvider _library;
  final SettingsProvider _settings;

  final PlaybackQueue _queue = PlaybackQueue();

  VideoPlayerController? _video;
  AudioPlayer? _audio;
  EqualizerController? _equalizer;

  Timer? _ticker;
  final List<StreamSubscription<dynamic>> _audioSubs = <StreamSubscription<dynamic>>[];
  Timer? _sleepTimer;
  Duration? _sleepRemaining;

  bool _playing = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _speed = 1.0;
  double _volume = 1.0;
  double _brightness = 1.0;
  bool _miniPlayer = false;
  bool _locked = false;
  bool _autoNext = true;
  String? _error;
  String? _errorDetails;
  bool _initialising = false;
  bool _completedHandled = false;
  ClosedCaptionFile? _captions;
  String? _captionsLabel;
  DateTime _lastProgressSave = DateTime.now();

  PlaybackQueue get queue => _queue;

  MediaItem? get current => _queue.current;

  bool get isPlaying => _playing;

  bool get isInitialising => _initialising;

  Duration get position => _position;

  Duration get duration => _duration;

  double get speed => _speed;

  double get volume => _volume;

  double get brightness => _brightness;

  bool get miniPlayer => _miniPlayer;

  bool get locked => _locked;

  bool get autoNext => _autoNext;

  String? get error => _error;

  /// The raw failure behind [error], for the details control. Never shown as
  /// the message itself.
  String? get errorDetails => _errorDetails;

  bool get hasCaptions => _captions != null;

  String? get captionsLabel => _captionsLabel;

  bool get hasVideoSurface => _video != null && _video!.value.isInitialized;

  VideoPlayerController? get videoController => _video;

  AudioPlayer? get audioPlayer => _audio;

  EqualizerController? get equalizer => _equalizer;

  bool get equalizerSupported => _equalizer?.supported ?? false;

  Duration? get sleepRemaining => _sleepRemaining;

  bool get isYoutube => current?.sourceType == MediaSourceType.youtube;

  double get progress {
    if (_duration.inMilliseconds <= 0) {
      return 0;
    }
    return (_position.inMilliseconds / _duration.inMilliseconds).clamp(0.0, 1.0);
  }

  Future<void> initialize() async {
    _autoNext = _settings.settings.autoPlayNext;
    _speed = _settings.settings.playbackSpeed;
    await _library.refreshHistory();
  }

  Future<void> playItem(MediaItem item, {List<MediaItem>? queue, int? index}) async {
    if (queue != null && queue.isNotEmpty) {
      final int start = index ?? queue.indexWhere((MediaItem m) => m.id == item.id);
      _queue.replace(queue, index: start < 0 ? 0 : start);
    } else if (_queue.current?.id != item.id) {
      _queue.replace(<MediaItem>[item]);
    }
    await _load(item);
  }

  /// A stream that StreamPlayerScreen resolved itself. The history records it
  /// so Continue watching knows the title; the engine stays with the screen.
  Future<void> adoptResolved(MediaItem item) async {
    // Only the history, not the queue: the stream screen owns the engine, and a
    // mini player over a queue the shared player cannot drive is a row of dead
    // buttons.
    await _library.saveProgress(
      mediaId: item.id,
      positionMs: 0,
      durationMs: item.durationMs ?? 0,
      privateMode: _settings.settings.privateMode,
    );
  }

  /// A position written by the stream screen, which owns its own player.
  Future<void> saveStreamProgress({
    required String mediaId,
    required Duration position,
    required Duration duration,
  }) =>
      _library.saveProgress(
        mediaId: mediaId,
        positionMs: position.inMilliseconds,
        durationMs: duration.inMilliseconds,
        privateMode: _settings.settings.privateMode,
      );

  Future<void> playQueue(List<MediaItem> items, {int startIndex = 0}) async {
    if (items.isEmpty) {
      return;
    }
    _queue.replace(items, index: startIndex);
    await _load(items[startIndex.clamp(0, items.length - 1)]);
  }

  /// A player that never answers used to leave the screen grey at 0:00 with no
  /// word said, which reads as a dead app. Half a minute is more than any local
  /// file needs and less than anyone will wait in silence.
  static const Duration _openLimit = Duration(seconds: 30);

  /// Runs a player call with a ceiling. Exposed so the ceiling itself is
  /// tested rather than assumed.
  static Future<T> bounded<T>(Future<T> work, Duration limit) => work.timeout(
        limit,
        onTimeout: () => throw TimeoutException('the player did not answer in ${limit.inSeconds}s'),
      );

  Future<void> _load(MediaItem item) async {
    await _disposeEngines();
    _error = null;
    _errorDetails = null;
    _position = Duration.zero;
    _duration = item.duration;
    _completedHandled = false;
    _captions = null;
    _captionsLabel = null;
    _initialising = true;
    notifyListeners();

    try {
      if (item.sourceType == MediaSourceType.youtube) {
        // A YouTube page is not a media URL: only the stream screen can resolve
        // it. Saying so beats a player stuck at 0:00 with no explanation.
        _error = AppLocale.t('player.needsResolve');
        _initialising = false;
        _playing = false;
        notifyListeners();
        return;
      }
      final String? localPath = item.localPath;
      // Windows has no in-app player plugin: hand the file to the system player
      // instead of showing a plugin exception as the error. This is the only
      // place that opens a file from outside the app, so history, the library
      // and the player all get the same answer.
      if (_desktop) {
        _initialising = false;
        _playing = false;
        _error = await _openWithSystemPlayer(localPath);
        notifyListeners();
        return;
      }
      if (item.kind == MediaKind.audio) {
        await _loadAudio(item, localPath);
      } else {
        await _loadVideo(item, localPath);
      }
      _startTicker();
      await _saveProgress(force: true);
    } catch (error) {
      // The screen shows a sentence a person can act on; the raw text stays
      // for the details control, because it is the only thing that tells a
      // missing file apart from a codec the device cannot decode.
      _errorDetails = '$error';
      _error = ErrorText.friendly(error);
      AppLogger.instance.error('Playback failed for ${item.title}', error);
    } finally {
      _initialising = false;
      notifyListeners();
    }
  }


  /// Hands a local file to the system player on a desktop.
  ///
  /// A row from history or the library can outlive its file - the user cleaned
  /// the folder, or moved the card. Asking the system to open a path that is not
  /// there throws a raw platform exception in English, so the file is checked
  /// first and the answer is always one short Arabic sentence.
  Future<String> _openWithSystemPlayer(String? localPath) async {
    final String path = localPath?.trim() ?? '';
    // A row from history or the library with no file on this device is not
    // something to hand to another app: it is a file that is not there.
    if (path.isEmpty || !File(path).existsSync()) {
      return AppLocale.t('player.fileMissing');
    }
    try {
      final bool opened = await launchUrl(Uri.file(path));
      return AppLocale.t(opened ? 'player.opensInSystemPlayer' : 'player.cannotOpenFile');
    } catch (error) {
      AppLogger.instance.error('Opening $path in the system player failed', error);
      return AppLocale.t('player.cannotOpenFile');
    }
  }

  Future<void> _loadAudio(MediaItem item, String? localPath) async {
    final AndroidEqualizer? effect = Platform.isAndroid ? AndroidEqualizer() : null;
    final AudioPlayer player = AudioPlayer(
      audioPipeline: AudioPipeline(androidAudioEffects: <AndroidAudioEffect>[if (effect != null) effect]),
    );
    _audio = player;
    _equalizer = EqualizerController(player: player, effect: effect);
    await _equalizer!.apply(_settings.settings.equalizerBands);
    // Applying gains is not the same as turning the effect on: Android keeps it
    // bypassed until it is enabled, so a custom curve used to do nothing.
    await _equalizer!.setEnabled(
      _settings.settings.equalizerBands.any((double gain) => gain.abs() > 0.01),
    );
    final audio_service.MediaItem tag = audio_service.MediaItem(
      id: item.id,
      title: item.title,
      artist: item.author,
      album: item.description,
    );
    if (localPath != null && File(localPath).existsSync()) {
      await bounded(
        player.setAudioSource(AudioSource.uri(Uri.file(localPath), tag: tag)),
        _openLimit,
      );
    } else if (item.sourceType.isNetwork) {
      await bounded(
        player.setAudioSource(AudioSource.uri(Uri.parse(item.sourceId), tag: tag)),
        _openLimit,
      );
    } else {
      throw StateError('Audio source is missing');
    }
    await player.setSpeed(_speed);
    await player.setVolume(_volume);
    // Every listen here outlives the player it belongs to unless it is kept and
    // cancelled, and a disposed AudioPlayer's streams then call into a provider
    // that has already let go of it.
    _audioSubs.add(player.processingStateStream.listen((ProcessingState state) {
      if (state == ProcessingState.completed) {
        _handleCompletion();
      }
    }));
    _audioSubs.add(player.playingStream.listen((bool playing) {
      _playing = playing;
      notifyListeners();
    }));
    _duration = player.duration ?? _duration;
    await player.play();
    _playing = true;
  }

  Future<void> _loadVideo(MediaItem item, String? localPath) async {
    final VideoPlayerController controller;
    if (localPath != null && File(localPath).existsSync()) {
      controller = VideoPlayerController.file(File(localPath));
    } else if (item.sourceType.isNetwork) {
      controller = VideoPlayerController.networkUrl(
        Uri.parse(item.sourceId),
        // A stream that was negotiated with headers is not playable without
        // them: ExoPlayer gets a 403 and the player sits there.
        httpHeaders: item.httpHeaders,
      );
    } else {
      throw StateError('Video source is missing');
    }
    _video = controller;
    await bounded(controller.initialize(), _openLimit);
    await controller.setLooping(false);
    await controller.setPlaybackSpeed(_speed);
    await controller.setVolume(_volume);
    await _loadSubtitleSidecar(item);
    controller.addListener(_onVideoTick);
    await controller.play();
    _playing = true;
    _duration = controller.value.duration;
  }

  Future<void> _loadSubtitleSidecar(MediaItem item) async {
    final String? path = item.localPath;
    if (path == null) {
      return;
    }
    for (final String extension in <String>['srt', 'vtt']) {
      final File candidate = File('${p.withoutExtension(path)}.$extension');
      if (candidate.existsSync()) {
        final String content = await candidate.readAsString();
        final ClosedCaptionFile file =
            extension == 'srt' ? SubRipCaptionFile(content) : WebVTTCaptionFile(content);
        _captions = file;
        _captionsLabel = p.basename(candidate.path);
        await _video?.setClosedCaptionFile(Future<ClosedCaptionFile>.value(file));
        return;
      }
    }
  }

  void _onVideoTick() {
    final VideoPlayerController? controller = _video;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }
    final Duration previousSecond = Duration(seconds: _position.inSeconds);
    _position = controller.value.position;
    _duration = controller.value.duration;
    _playing = controller.value.isPlaying;
    // The controller ticks many times a second; the screen only needs a new
    // frame when the clock does, or the whole player rebuilds for nothing.
    final bool secondChanged = Duration(seconds: _position.inSeconds) != previousSecond;
    if (_duration.inMilliseconds > 0 &&
        _position.inMilliseconds >= _duration.inMilliseconds - 300 &&
        !_completedHandled) {
      _handleCompletion();
    }
    if (secondChanged || !_playing) {
      notifyListeners();
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (Timer timer) async {
      final AudioPlayer? player = _audio;
      if (player != null) {
        _position = player.position;
        final Duration? total = player.duration;
        if (total != null) {
          _duration = total;
        }
        notifyListeners();
      }
      final DateTime now = DateTime.now();
      if (now.difference(_lastProgressSave).inSeconds >= 5) {
        _lastProgressSave = now;
        await _saveProgress();
      }
    });
  }

  Future<void> _saveProgress({bool force = false}) async {
    final MediaItem? item = current;
    if (item == null || item.sourceType == MediaSourceType.youtube) {
      return;
    }
    if (!force && _position.inSeconds < 3) {
      return;
    }
    await _library.saveProgress(
      mediaId: item.id,
      positionMs: _position.inMilliseconds,
      durationMs: _duration.inMilliseconds,
      privateMode: _settings.settings.privateMode,
    );
  }

  Future<void> _handleCompletion() async {
    if (_completedHandled) {
      return;
    }
    _completedHandled = true;
    await _saveProgress(force: true);
    _playing = false;
    notifyListeners();
    if (_autoNext && _settings.settings.autoPlayNext) {
      await next();
    }
  }

  Future<void> togglePlay() async {
    final VideoPlayerController? video = _video;
    if (video != null) {
      if (video.value.isPlaying) {
        await video.pause();
        _playing = false;
      } else {
        await video.play();
        _playing = true;
      }
      notifyListeners();
      return;
    }
    final AudioPlayer? player = _audio;
    if (player != null) {
      if (player.playing) {
        await player.pause();
      } else {
        await player.play();
      }
      _playing = player.playing;
      notifyListeners();
    }
  }

  Future<void> seek(Duration position) async {
    Duration clamped = position < Duration.zero ? Duration.zero : position;
    if (_duration > Duration.zero && clamped > _duration) {
      clamped = _duration;
    }
    await _video?.seekTo(clamped);
    await _audio?.seek(clamped);
    _position = clamped;
    notifyListeners();
  }

  Future<void> setSpeed(double value) async {
    _speed = value.clamp(0.25, 3.0);
    await _video?.setPlaybackSpeed(_speed);
    await _audio?.setSpeed(_speed);
    await _settings.setPlaybackSpeed(_speed);
    notifyListeners();
  }

  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0);
    await _video?.setVolume(_volume);
    await _audio?.setVolume(_volume);
    notifyListeners();
  }

  void setBrightness(double value) {
    _brightness = value.clamp(0.25, 1.0);
    notifyListeners();
  }

  void setMiniPlayer(bool value) {
    _miniPlayer = value;
    notifyListeners();
  }

  void toggleLock() {
    _locked = !_locked;
    notifyListeners();
  }

  void setAutoNext(bool value) {
    _autoNext = value;
    notifyListeners();
  }

  Future<void> next() async {
    final MediaItem? item = _queue.next();
    if (item == null) {
      // End of the queue. The track that just finished stays loaded and paused
      // so the mini player keeps it, instead of the player emptying itself the
      // moment a video ends.
      _playing = false;
      notifyListeners();
      return;
    }
    await _load(item);
  }

  Future<void> previous() async {
    final MediaItem? item = _queue.previous();
    if (item == null) {
      await seek(Duration.zero);
      return;
    }
    await _load(item);
  }

  Future<void> jumpTo(int index) async {
    final MediaItem? item = _queue.jumpTo(index);
    if (item != null) {
      await _load(item);
    }
  }

  String cycleRepeat() {
    final String mode = _queue.cycleRepeat();
    unawaited(_settings.setAudioRepeat(mode));
    notifyListeners();
    return mode;
  }

  bool toggleShuffle() {
    final bool value = _queue.toggleShuffle();
    unawaited(_settings.setAudioShuffle(value));
    notifyListeners();
    return value;
  }

  void startSleepTimer(Duration? duration) {
    _sleepTimer?.cancel();
    if (duration == null) {
      _sleepRemaining = null;
      notifyListeners();
      return;
    }
    _sleepRemaining = duration;
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (Timer timer) async {
      final Duration? remaining = _sleepRemaining;
      if (remaining == null) {
        timer.cancel();
        return;
      }
      final Duration next = remaining - const Duration(seconds: 1);
      if (next <= Duration.zero) {
        timer.cancel();
        _sleepRemaining = null;
        await pausePlayback();
        notifyListeners();
        return;
      }
      _sleepRemaining = next;
      notifyListeners();
    });
    notifyListeners();
  }

  Future<void> pausePlayback() async {
    if (_video != null && _video!.value.isPlaying) {
      await _video!.pause();
    }
    final AudioPlayer? player = _audio;
    if (player != null && player.playing) {
      await player.pause();
    }
    _playing = false;
    await _saveProgress(force: true);
    notifyListeners();
  }

  Future<void> stop() async {
    await _saveProgress(force: true);
    await _disposeEngines();
    _queue.replace(<MediaItem>[]);
    _position = Duration.zero;
    _duration = Duration.zero;
    _playing = false;
    _miniPlayer = false;
    notifyListeners();
  }

  Future<void> addToQueue(MediaItem item) async {
    _queue.append(item);
    notifyListeners();
  }

  Future<void> playNext(MediaItem item) async {
    _queue.addNext(item);
    notifyListeners();
  }

  Future<void> _disposeEngines() async {
    for (final StreamSubscription<dynamic> sub in _audioSubs) {
      await sub.cancel();
    }
    _audioSubs.clear();
    _ticker?.cancel();
    _ticker = null;
    final VideoPlayerController? video = _video;
    _video = null;
    if (video != null) {
      video.removeListener(_onVideoTick);
      await video.dispose();
    }
    final AudioPlayer? player = _audio;
    _audio = null;
    _equalizer?.dispose();
    _equalizer = null;
    if (player != null) {
      await player.dispose();
    }
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    unawaited(_disposeEngines());
    super.dispose();
  }
}
