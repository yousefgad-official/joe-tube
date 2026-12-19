import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../../core/localization/app_locale.dart';
import '../../../data/ytdlp/stream_url_cache.dart';

import '../../../core/filter/content_filter.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/utils/diagnostics.dart';
import '../../../core/utils/logger.dart';
import '../../../core/utils/url_guard.dart';
import '../../../data/platform/notification_service.dart';
import '../../../data/ytdlp/ytdlp_service.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/entities/media_item.dart';
import '../../providers/player_provider.dart';
import '../../../core/utils/error_text.dart';

/// Resolves a video through yt-dlp and plays the direct stream with ExoPlayer
/// (video_player). No WebView, no embedded site player, no ads.
class StreamPlayerScreen extends StatefulWidget {
  const StreamPlayerScreen({super.key, required this.video, this.service});

  final YtdlpVideo video;
  final YtdlpService? service;

  @override
  State<StreamPlayerScreen> createState() => _StreamPlayerScreenState();
}

class _StreamPlayerScreenState extends State<StreamPlayerScreen> {
  late final YtdlpService _service = widget.service ?? YtdlpService();
  final NotificationService _notifications = NotificationService();
  static const MethodChannel _pipChannel = MethodChannel('joetube/pip');

  VideoPlayerController? _controller;
  String _status = AppLocale.t('stream.preparing');
  String? _error;
  String _errorDetails = '';
  bool _audioMissing = false;
  bool _canOpenExternally = false;
  Timer? _ticker;
  bool _audioOnly = false;
  StreamSubscription<YtdlpProgress>? _progressSub;
  double _downloadPercent = -1;
  String? _downloadedPath;

  bool get _downloading => _downloadPercent >= 0;

  Future<void> _download() async {
    if (_downloading) {
      return;
    }
    setState(() {
      _downloadPercent = 0;
      _downloadedPath = null;
    });
    final Directory base = await getApplicationDocumentsDirectory();
    final Directory target = Directory('${base.path}/JoeTube');
    await target.create(recursive: true);
    _progressSub = _service.progress.listen((YtdlpProgress progress) {
      if (!mounted) {
        return;
      }
      setState(() => _downloadPercent = progress.percent);
    });
    try {
      final YtdlpDownloadResult result = await _service.download(
        widget.video.webpageUrl,
        target.path,
        audioOnly: _audioOnly,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _downloadPercent = -1;
        _downloadedPath = result.succeeded
            ? (result.publicPath.isNotEmpty ? 'Downloads/JoeTube/${result.path.split('/').last}' : result.path)
            : null;
      });
      final String shown = result.publicPath.isNotEmpty
          ? 'Downloads/JoeTube/${result.path.split('/').last}'
          : result.path;
      if (result.succeeded) {
        await _notifications.downloadFinished(AppLocale.t('stream.downloaded'), path: shown);
      } else {
        await _notifications.downloadFailed(
          AppLocale.t('stream.downloadFailed'),
          // The shade is read by a person, not by a log reader: a raw
          // PlatformException there is noise in the wrong language.
          result.error.isEmpty
              ? AppLocale.t('stream.notDownloadable')
              : ErrorText.friendly(result.error),
        );
      }
      if (!mounted) {
        return;
      }
      final String notificationState = await _notifications.permissionState();
      if (!mounted) {
        return;
      }
      final bool notificationsOff = notificationState != 'granted';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.succeeded
              ? (notificationsOff
                  ? AppLocale.n('stream.savedNotificationsOff', <String, Object>{'path': shown})
                  : AppLocale.n('stream.savedAt', <String, Object>{'path': shown}))
              : AppLocale.n('stream.downloadFailedDetail', <String, Object>{
                  'reason': result.error.isEmpty ? AppLocale.t('stream.notAvailable') : result.error,
                })),
          action: notificationsOff
              ? SnackBarAction(
                  label: AppLocale.t('stream.settings'),
                  onPressed: () => _notifications.openSystemSettings(),
                )
              : null,
        ),
      );
    } catch (error) {
      await _notifications.downloadFailed(AppLocale.t('stream.downloadFailed'), ErrorText.friendly(error));
      if (!mounted) {
        return;
      }
      setState(() => _downloadPercent = -1);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(AppLocale.n('stream.downloadFailedDetail', <String, Object>{'reason': '$error'}))));
    } finally {
      await _progressSub?.cancel();
      _progressSub = null;
    }
  }

  Future<void> _enterPip() async {
    try {
      await _pipChannel.invokeMethod<bool>('enter');
    } catch (_) {
      // PiP is unavailable on this device or OS version.
    }
  }

  Future<void> _loadSpeed() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final double stored = prefs.getDouble(_speedKey) ?? 1;
      if (!mounted) {
        return;
      }
      if (_speeds.contains(stored)) {
        setState(() => _speed = stored);
        await _controller?.setPlaybackSpeed(stored);
      }
    } catch (error) {
      AppLogger.instance.warning('Could not read the playback speed', error);
    }
  }

  Future<void> _setSpeed(double value) async {
    setState(() => _speed = value);
    await _controller?.setPlaybackSpeed(value);
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_speedKey, value);
    } catch (error) {
      AppLogger.instance.warning('Could not save the playback speed', error);
    }
  }

  Future<void> _pickSpeed() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(AppLocale.t('stream.playbackSpeed')),
            ),
            for (final double value in _speeds)
              ListTile(
                title: Text('${value == value.roundToDouble() ? value.toStringAsFixed(1) : value}×'),
                trailing: value == _speed ? const Icon(Icons.check) : null,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _setSpeed(value);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadSpeed();
    _resolve();
  }

  /// Bumped on every resolve. A resolve that finishes after a newer one started
  /// throws its result away instead of overwriting the screen.
  int _resolveGeneration = 0;

  Future<void> _resolve() async {
    final int generation = ++_resolveGeneration;
    if (!UrlGuard.isAllowed(widget.video.webpageUrl)) {
      setState(() {
        _error = AppLocale.t('stream.badScheme');
        _errorDetails = '';
        _canOpenExternally = false;
      });
      return;
    }
    final Stopwatch watch = Stopwatch()..start();
    _ticker?.cancel();
    setState(() {
      _status = AppLocale.n('stream.preparingSeconds', <String, Object>{'seconds': 0});
      _error = null;
      _errorDetails = '';
      _canOpenExternally = false;
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (!mounted) {
        return;
      }
      setState(() => _status =
        AppLocale.n('stream.preparingSeconds', <String, Object>{'seconds': watch.elapsed.inSeconds}));
    });
    AppLogger.instance.debug('resolve start');
    // Kept outside the try so the failure message can still say which host and
    // which codec the player was given when initialisation is what failed.
    YtdlpVideo? resolvedSoFar;
    try {
      await ContentFilter.instance.load();
      if (ContentFilter.instance.blocksContent(
        webpageUrl: widget.video.webpageUrl,
        title: widget.video.title,
        uploader: widget.video.uploader,
        description: widget.video.description,
        ageLimit: widget.video.ageLimit,
      )) {
        setState(() => _error = AppLocale.t('stream.blockedByFilter'));
        return;
      }
      // Bounded: a resolve that has not produced a stream in 75 seconds is not
      // going to, and the screen must say so instead of spinning forever.
      final YtdlpVideo resolved = await _service
          .extract(widget.video.webpageUrl, audioOnly: _audioOnly)
          .timeout(const Duration(seconds: 75));
      resolvedSoFar = resolved;
      // The proof reads this line: the player has to be on a direct stream, not
      // on a watch page whose own player would carry ads.
      final Uri? streamUri = Uri.tryParse(resolved.streamUrl);
      AppLogger.instance.info(
        'PLAY host=${streamUri?.host ?? ''} scheme=${streamUri?.scheme ?? ''} kind=${resolved.streamUrl.contains('.m3u8') ? 'hls' : 'file'}',
      );
      if (resolved.streamUrl.isEmpty) {
        setState(() {
          _error = AppLocale.t('stream.noPlayableVersion');
          _errorDetails = 'yt-dlp returned no stream URL for ${widget.video.webpageUrl}';
        });
        return;
      }
      // The next tap on this result plays straight away.
      StreamUrlCache.instance.write(
        widget.video.id.isEmpty ? widget.video.webpageUrl : widget.video.id,
        resolved.streamUrl,
        headers: resolved.httpHeaders,
      );
      if (mounted) {
        setState(() => _status = resolved.title.isEmpty ? widget.video.title : resolved.title);
      }
      if (resolved.audioUrl.isNotEmpty) {
        // Video-only stream: play it, but say so instead of pretending it has sound.
        _audioMissing = true;
      }
      // The bundled video_player has no Windows/Linux/macOS implementation, so
      // on desktop the resolved stream is handed to the system player.
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        final bool opened =
            await launchUrl(Uri.parse(resolved.streamUrl), mode: LaunchMode.externalApplication);
        if (!mounted) {
          return;
        }
        setState(() {
          _status = resolved.title.isEmpty ? widget.video.title : resolved.title;
          _error = opened ? null : AppLocale.t('stream.systemPlayerRefused');
          _errorDetails = opened ? '' : 'launchUrl returned false for ${resolved.streamUrl}';
        });
        return;
      }
      await _controller?.dispose();
      // The stream URL is useless without the headers yt-dlp negotiated:
      // YouTube answers a bare request with 403 and the player just waits.
      final VideoPlayerController controller = VideoPlayerController.networkUrl(
        Uri.parse(resolved.streamUrl),
        httpHeaders: resolved.httpHeaders,
      );
      AppLogger.instance.debug(
        'player init start ms=${watch.elapsedMilliseconds} headers=${resolved.httpHeaders.length}',
      );
      await controller.initialize().timeout(const Duration(seconds: 45));
      AppLogger.instance.debug(
        'player init done ms=${watch.elapsedMilliseconds} '
        'size=${controller.value.size} duration=${controller.value.duration.inSeconds}s',
      );
      controller.addListener(_onTick);
      // The shared player recorded the start; from here the screen itself has to
      // keep the position, or Continue watching stays at zero for every result
      // opened from search.
      _progressTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        final VideoPlayerController? live = _controller;
        if (live == null || !live.value.isInitialized || !live.value.isPlaying) {
          return;
        }
        unawaited(_saveProgress(live.value.position, live.value.duration));
      });
      if (_speed != 1) {
        await controller.setPlaybackSpeed(_speed);
      }
      await controller.play();
      if (mounted && generation == _resolveGeneration) {
        // The mini player and Continue watching follow the screen now.
        await context.read<PlayerProvider>().adoptResolved(
              MediaItem(
                id: widget.video.id.isEmpty ? widget.video.webpageUrl : widget.video.id,
                title: resolved.title.isEmpty ? widget.video.title : resolved.title,
                kind: MediaKind.video,
                sourceType: MediaSourceType.directUrl,
                sourceId: widget.video.webpageUrl.isEmpty
                    ? resolved.streamUrl
                    : widget.video.webpageUrl,
                author: widget.video.uploader.isEmpty ? null : widget.video.uploader,
                thumbnailUrl:
                    widget.video.thumbnail.isEmpty ? null : widget.video.thumbnail,
                durationMs: resolved.durationSeconds > 0
                    ? (resolved.durationSeconds * 1000).round()
                    : (widget.video.durationSeconds * 1000).round(),
              ),
            );
      }
      if (!mounted || generation != _resolveGeneration) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _status = resolved.title.isEmpty ? widget.video.title : resolved.title;
      });
    } catch (error) {
      final String raw = error.toString();
      final bool botCheck = raw.contains('BOT_CHECK');
      final bool refused = raw.contains('REFUSED');
      final bool timedOut = error is TimeoutException;
      // ignore: avoid_print
      AppLogger.instance.warning('resolve failed ms=${watch.elapsedMilliseconds} bot=$botCheck timeout=$timedOut');
      if (!mounted || generation != _resolveGeneration) {
        return;
      }
      final String network = await Diagnostics.network();
      if (!mounted) {
        return;
      }
      setState(() {
        _error = botCheck
            ? AppLocale.t('stream.botCheck')
            : refused
                ? AppLocale.t('error.streamRefused')
                : timedOut
                    ? AppLocale.t('stream.prepareTimedOut')
                    : AppLocale.t('stream.cannotPlayLink');
        final Uri? tried = Uri.tryParse(resolvedSoFar?.streamUrl ?? '');
        final String where = resolvedSoFar == null
            ? 'no stream was handed to the player'
            : 'host=${tried?.host ?? ''} codec=${resolvedSoFar.vcodec}';
        _errorDetails = '${raw.trim()}\n$where\n\n$network';
        _canOpenExternally = true;
      });
    } finally {
      _ticker?.cancel();
      _ticker = null;
      if (mounted) {
        setState(() => _status = widget.video.title);
      }
    }
  }

  Future<void> _openExternally() async {
    final Uri target = Uri.tryParse(widget.video.webpageUrl) ?? Uri.parse('https://www.youtube.com');
    final bool opened = await launchUrl(target, mode: LaunchMode.externalApplication);
    if (!mounted) {
      return;
    }
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocale.t('stream.noAppForLink'))),
      );
    }
  }

  Future<void> _diagnose() async {
    setState(() {
      _status = AppLocale.t('stream.collectingDetails');
      _errorDetails = '';
    });
    String report;
    try {
      report = await _service.probe(widget.video.webpageUrl);
    } catch (error) {
      report = AppLocale.n('stream.detailsUnavailable', <String, Object>{'error': '$error'});
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _status = widget.video.title;
      _errorDetails = report;
    });
    await _showReport(AppLocale.t('stream.reportTitle'), report);
  }

  /// Build details stay out of the visible dialog but stay in the copied text,
  /// so a paste still names the exact yt-dlp build being debugged.
  static String _visibleReport(String body) {
    return body
        .split('\n')
        .where((String line) =>
            !line.startsWith('yt-dlp ') &&
            !line.startsWith('version=') &&
            !line.startsWith('update=') &&
            !line.startsWith('js='))
        .join('\n')
        .trim();
  }

  Future<void> _showReport(String title, String body) {
    final String visible = _visibleReport(body);
    return showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: SelectableText(
            visible.isEmpty ? body : visible,
            style: const TextStyle(fontSize: 12),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: body));
              Navigator.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(AppLocale.t('stream.copied'))),
              );
            },
            child: Text(AppLocale.t('stream.copy')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(AppLocale.t('common.close')),
          ),
        ],
      ),
    );
  }

  int _lastSecond = -1;

  Future<void> _saveProgress(Duration position, Duration duration) async {
    final String id = widget.video.id.isEmpty ? widget.video.webpageUrl : widget.video.id;
    if (id.isEmpty || position.inSeconds < 3) {
      return;
    }
    try {
      await context.read<PlayerProvider>().saveStreamProgress(
            mediaId: id,
            position: position,
            duration: duration,
          );
    } catch (_) {
      // Losing a progress write is not worth interrupting playback.
    }
  }

  void _onTick() {
    final VideoPlayerController? controller = _controller;
    if (controller == null || !mounted) {
      return;
    }
    // The controller ticks many times a second and the progress bar only moves
    // on whole seconds, so the screen is rebuilt once a second instead.
    final int second = controller.value.position.inSeconds;
    if (second == _lastSecond && controller.value.isPlaying) {
      return;
    }
    _lastSecond = second;
    setState(() {});
  }

  /// Real full screen: system bars gone, both orientations allowed, and the
  /// back gesture leaves it instead of leaving the screen.
  bool _fullscreen = false;

  /// Playback speed, remembered across restarts, for video and audio alike.
  static const String _speedKey = 'player_speed';
  static const List<double> _speeds = <double>[0.5, 0.75, 1, 1.25, 1.5, 1.75, 2];
  double _speed = 1;
  bool _controlsVisible = true;
  Timer? _controlsTimer;
  Timer? _progressTimer;

  Future<void> _enterFullscreen() async {
    // The mode switches first and the platform follows: a slow channel call
    // must not leave the screen looking unchanged after a tap.
    setState(() {
      _fullscreen = true;
      _controlsVisible = true;
    });
    _scheduleHideControls();
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
      DeviceOrientation.portraitUp,
    ]);
  }

  Future<void> _exitFullscreen() async {
    _controlsTimer?.cancel();
    setState(() {
      _fullscreen = false;
      _controlsVisible = true;
    });
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
      DeviceOrientation.portraitUp,
    ]);
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) {
      _scheduleHideControls();
    } else {
      _controlsTimer?.cancel();
    }
  }

  void _scheduleHideControls() {
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _fullscreen) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  @override
  void dispose() {
    _controlsTimer?.cancel();
    _progressTimer?.cancel();
    if (_fullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations(const <DeviceOrientation>[DeviceOrientation.portraitUp]);
    }
    _ticker?.cancel();
    _progressSub?.cancel();
    final VideoPlayerController? controller = _controller;
    _controller = null;
    controller?.removeListener(_onTick);
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final VideoPlayerController? controller = _controller;
    return PopScope(
      // In full screen the back gesture exits full screen first.
      canPop: !_fullscreen,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop && _fullscreen) {
          _exitFullscreen();
        }
      },
      child: _fullscreen ? _fullscreenScaffold(context, controller) : _normalScaffold(context, controller),
    );
  }

  /// Full screen: the video fills the display, a tap brings the controls back,
  /// and the same toolbar actions are reachable from the overlay.
  Widget _fullscreenScaffold(BuildContext context, VideoPlayerController? controller) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: _toggleControls,
        behavior: HitTestBehavior.opaque,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (controller != null && controller.value.isInitialized)
              Center(
                child: AspectRatio(
                  aspectRatio: controller.value.aspectRatio == 0 ? 16 / 9 : controller.value.aspectRatio,
                  child: VideoPlayer(controller),
                ),
              )
            else if (_error == null)
              const Center(child: CircularProgressIndicator())
            else
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            if (_controlsVisible) ...<Widget>[
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  child: Row(
                    children: <Widget>[
                      IconButton(
                        tooltip: AppLocale.t('stream.exitFullscreen'),
                        color: Colors.white,
                        icon: const Icon(Icons.fullscreen_exit),
                        onPressed: _exitFullscreen,
                      ),
                      Expanded(
                        child: Text(
                          _status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      IconButton(
                        tooltip: AppLocale.t('stream.floatWindow'),
                        color: Colors.white,
                        icon: const Icon(Icons.picture_in_picture_alt),
                        onPressed: _enterPip,
                      ),
                    ],
                  ),
                ),
              ),
              if (controller != null && controller.value.isInitialized)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: VideoProgressIndicator(
                            controller,
                            allowScrubbing: true,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                        Row(
                          children: <Widget>[
                            const SizedBox(width: 4),
                            IconButton(
                              color: Colors.white,
                              icon: Icon(controller.value.isPlaying ? Icons.pause : Icons.play_arrow),
                              onPressed: () {
                                controller.value.isPlaying ? controller.pause() : controller.play();
                                _scheduleHideControls();
                              },
                            ),
                            Text(
                              '${Formatters.duration(controller.value.position)} / ${Formatters.duration(controller.value.duration)}',
                              style: const TextStyle(color: Colors.white),
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed: _pickSpeed,
                              child: Text(
                                '$_speed×',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                            IconButton(
                              color: Colors.white,
                              tooltip: AppLocale.t('stream.floatWindow'),
                              icon: const Icon(Icons.fullscreen_exit),
                              onPressed: _exitFullscreen,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _normalScaffold(BuildContext context, VideoPlayerController? controller) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_status, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: <Widget>[
          IconButton(
            tooltip: AppLocale.t('stream.fullscreen'),
            icon: const Icon(Icons.fullscreen),
            onPressed: _enterFullscreen,
          ),
          IconButton(
            tooltip: AppLocale.t('stream.download'),
            icon: _downloading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(value: _downloadPercent / 100, strokeWidth: 2),
                  )
                : const Icon(Icons.download),
            onPressed: _download,
          ),
          IconButton(
            tooltip: AppLocale.t('stream.floatWindow'),
            icon: const Icon(Icons.picture_in_picture_alt),
            onPressed: _enterPip,
          ),
          IconButton(
            tooltip: AppLocale.t(_audioOnly ? 'stream.video' : 'stream.audioOnly'),
            icon: Icon(_audioOnly ? Icons.videocam : Icons.headphones),
            onPressed: () {
              setState(() => _audioOnly = !_audioOnly);
              _resolve();
            },
          ),
          IconButton(
            tooltip: AppLocale.t('common.retry'),
            icon: const Icon(Icons.refresh),
            onPressed: _resolve,
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: <Widget>[
                      if (_errorDetails.isNotEmpty)
                        OutlinedButton(
                          onPressed: () => _showReport(AppLocale.t('stream.reportTitle'), _errorDetails),
                          child: Text(AppLocale.t('common.details')),
                        ),
                      OutlinedButton(
                        onPressed: _diagnose,
                        child: Text(AppLocale.t('stream.runDiagnostics')),
                      ),
                      if (_canOpenExternally)
                        FilledButton.icon(
                          onPressed: _openExternally,
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: Text(AppLocale.t('stream.openInYoutube')),
                        ),
                      OutlinedButton(
                        onPressed: _resolve,
                        child: Text(AppLocale.t('common.retry')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          if (_audioMissing)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                AppLocale.t('stream.silentVideo'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (controller != null && controller.value.isInitialized)
            AspectRatio(
              aspectRatio: controller.value.aspectRatio == 0 ? 16 / 9 : controller.value.aspectRatio,
              child: VideoPlayer(controller),
            )
          else if (_error == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(),
            ),
          if (controller != null && controller.value.isInitialized)
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: <Widget>[
                  VideoProgressIndicator(controller, allowScrubbing: true, padding: const EdgeInsets.symmetric(vertical: 8)),
                  Row(
                    children: <Widget>[
                      IconButton(
                        tooltip: AppLocalizations.of(context).t(controller.value.isPlaying ? 'player.pause' : 'player.play'),
                        icon: Icon(controller.value.isPlaying ? Icons.pause : Icons.play_arrow),
                        onPressed: () {
                          controller.value.isPlaying ? controller.pause() : controller.play();
                        },
                      ),
                      Text(
                        '${Formatters.duration(controller.value.position)} / ${Formatters.duration(controller.value.duration)}',
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: _pickSpeed,
                        child: Text('$_speed×'),
                      ),
                    ],
                  ),
                  Text(widget.video.title, style: Theme.of(context).textTheme.titleMedium),
                  if (_downloadedPath != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        AppLocale.n('stream.savedPath', <String, Object>{'path': '$_downloadedPath'}),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  if (widget.video.uploader.isNotEmpty)
                    Text(widget.video.uploader, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
        ],
      ),
    );
  }

}
