import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../core/utils/logger.dart';
import '../../core/utils/url_guard.dart';

/// One video as yt-dlp describes it. [webpageUrl] is what the app stores and
/// re-resolves later; [url] is the direct stream the player opens.
class YtdlpVideo {
  const YtdlpVideo({
    required this.id,
    required this.title,
    required this.uploader,
    required this.durationSeconds,
    required this.thumbnail,
    required this.webpageUrl,
    required this.streamUrl,
    this.audioUrl = '',
    this.httpHeaders = const <String, String>{},
    required this.ext,
    required this.filesize,
    required this.ageLimit,
    required this.isLive,
    required this.description,
    this.vcodec = '',
  });

  final String id;
  final String title;
  final String uploader;
  final double durationSeconds;
  final String thumbnail;
  final String webpageUrl;
  final String streamUrl;
  final String audioUrl;

  /// Headers yt-dlp says the stream needs. YouTube's media URLs reject a
  /// request without them, which looks like a player that never opens.
  final Map<String, String> httpHeaders;
  final String ext;
  final int filesize;
  final int ageLimit;
  final bool isLive;
  final String description;

  /// The codecs behind [streamUrl] ("avc1…/mp4a…"). A phone that cannot decode
  /// what was chosen fails with the same "Source error" as a refused link, so
  /// the failure message carries this instead of guessing.
  final String vcodec;

  Duration get duration => Duration(milliseconds: (durationSeconds * 1000).round());

  static YtdlpVideo fromMap(Map<dynamic, dynamic> map) {
    return YtdlpVideo(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? '').toString(),
      uploader: (map['uploader'] ?? '').toString(),
      durationSeconds: (map['durationSeconds'] as num?)?.toDouble() ?? 0,
      thumbnail: (map['thumbnail'] ?? '').toString(),
      webpageUrl: (map['webpageUrl'] ?? '').toString(),
      streamUrl: (map['url'] ?? '').toString(),
      audioUrl: (map['audioUrl'] ?? '').toString(),
      httpHeaders: _headers(map['httpHeaders']),
      ext: (map['ext'] ?? 'mp4').toString(),
      filesize: (map['filesize'] as num?)?.toInt() ?? 0,
      ageLimit: (map['ageLimit'] as num?)?.toInt() ?? 0,
      isLive: map['isLive'] == true,
      description: (map['description'] ?? '').toString(),
      vcodec: (map['vcodec'] ?? '').toString(),
    );
  }
}

Map<String, String> _headers(Object? raw) {
  if (raw is Map) {
    return raw.map((Object? key, Object? value) =>
        MapEntry<String, String>(key.toString(), value.toString()));
  }
  return const <String, String>{};
}

class YtdlpDownloadResult {
  const YtdlpDownloadResult({
    required this.exitCode,
    required this.path,
    required this.output,
    required this.error,
    this.publicPath = '',
  });

  final int exitCode;
  final String path;
  final String publicPath;
  final String output;
  final String error;

  bool get succeeded => exitCode == 0 && path.isNotEmpty;

  static YtdlpDownloadResult fromMap(Map<dynamic, dynamic> map) {
    return YtdlpDownloadResult(
      exitCode: (map['exitCode'] as num?)?.toInt() ?? -1,
      path: (map['path'] ?? '').toString(),
      publicPath: (map['publicPath'] ?? '').toString(),
      output: (map['output'] ?? '').toString(),
      error: (map['error'] ?? '').toString(),
    );
  }
}

class YtdlpProgress {
  const YtdlpProgress({required this.url, required this.percent, required this.etaSeconds});

  final String url;
  final double percent;
  final int etaSeconds;
}

/// Dart side of the bundled yt-dlp. Nothing here talks to the network itself:
/// the native side runs yt-dlp, which does the extraction and the download.
class YtdlpService {
  YtdlpService({MethodChannel? channel, EventChannel? progress, bool? native})
      : _channel = channel ?? const MethodChannel('joetube/ytdlp'),
        _progressChannel = progress ?? const EventChannel('joetube/ytdlp/progress'),
        _nativeOverride = native;

  final MethodChannel _channel;
  final EventChannel _progressChannel;
  final bool? _nativeOverride;

  Stream<YtdlpProgress>? _progressStream;

  /// Windows, Linux and macOS have no MethodChannel implementation: there the
  /// app runs a real yt-dlp binary next to the executable. A test can say which
  /// side it wants to exercise instead of depending on the host platform.
  bool get isDesktop => !(_nativeOverride ?? (Platform.isAndroid || Platform.isIOS));

  Stream<YtdlpProgress> get progress {
    if (isDesktop) {
      return DesktopYtdlp.instance.progress;
    }
    _progressStream ??= _progressChannel.receiveBroadcastStream().map((dynamic event) {
      final Map<dynamic, dynamic> map = event as Map<dynamic, dynamic>;
      return YtdlpProgress(
        url: (map['url'] ?? '').toString(),
        percent: (map['percent'] as num?)?.toDouble() ?? 0,
        etaSeconds: (map['etaSeconds'] as num?)?.toInt() ?? 0,
      );
    });
    return _progressStream!;
  }

  Future<String> version() async {
    if (isDesktop) {
      return DesktopYtdlp.instance.version();
    }
    final String? value = await _channel.invokeMethod<String>('version');
    return value ?? '';
  }

  Future<YtdlpVideo> extract(String url, {bool audioOnly = false}) async {
    UrlGuard.requireAllowed(url);
    if (isDesktop) {
      return DesktopYtdlp.instance.extract(url, audioOnly: audioOnly);
    }
    final Map<dynamic, dynamic>? map =
        await _channel.invokeMethod<Map<dynamic, dynamic>>('extract', <String, dynamic>{
      'url': url,
      'audioOnly': audioOnly,
    });
    if (map == null) {
      throw StateError('yt-dlp returned nothing for $url');
    }
    return YtdlpVideo.fromMap(map);
  }

  /// Runs a matrix of yt-dlp attempts on the device and returns the full
  /// report: version, update status, JavaScript runtime and every attempt's
  /// stderr, so a failure can be read instead of guessed.
  Future<String> probe(String url) async {
    UrlGuard.requireAllowed(url);
    if (isDesktop) {
      return DesktopYtdlp.instance.probe(url);
    }
    final String? value = await _channel.invokeMethod<String>('probe', <String, dynamic>{'url': url});
    return value ?? '';
  }

  /// Starts the engine before anyone asks it something.
  ///
  /// The first call into yt-dlp pays for the Python runtime, ffmpeg and the
  /// JavaScript check: measured at 36 seconds on a cold phone. Doing it while
  /// the first frame is on screen turns that wait into background work instead
  /// of a frozen first search.
  Future<void> warmUp() async {
    try {
      await _channel.invokeMethod<String>('version');
    } catch (error) {
      // A warm-up that fails costs nothing: the first real call reports it.
      AppLogger.instance.warning('Engine warm-up failed: $error');
    }
  }

  Future<List<YtdlpVideo>> search(String query, {int limit = 20}) async {
    if (isDesktop) {
      return DesktopYtdlp.instance.search(query, limit: limit);
    }
    final List<dynamic>? rows =
        await _channel.invokeMethod<List<dynamic>>('search', <String, dynamic>{
      'query': query,
      'limit': limit,
    });
    if (rows == null) {
      return const <YtdlpVideo>[];
    }
    return rows
        .whereType<Map<dynamic, dynamic>>()
        .map(YtdlpVideo.fromMap)
        .toList(growable: false);
  }

  /// How many downloads the native side runs at once.
  Future<String> setConcurrency(int value) async {
    if (isDesktop) {
      return 'desktop';
    }
    try {
      final String? result =
          await _channel.invokeMethod<String>('setConcurrency', <String, dynamic>{'value': value});
      return result ?? 'none';
    } catch (error) {
      AppLogger.instance.error('Could not set the download concurrency', error);
      return 'failed';
    }
  }

  Future<YtdlpDownloadResult> download(
    String url,
    String directory, {
    bool audioOnly = false,
    bool playlist = false,
    String? taskId,
  }) async {
    UrlGuard.requireAllowed(url);
    if (isDesktop) {
      return DesktopYtdlp.instance.download(url, directory, audioOnly: audioOnly, playlist: playlist);
    }
    final Map<dynamic, dynamic>? map =
        await _channel.invokeMethod<Map<dynamic, dynamic>>('download', <String, dynamic>{
      'url': url,
      'dir': directory,
      'taskId': taskId,
      'audioOnly': audioOnly,
      'playlist': playlist,
    });
    if (map == null) {
      throw StateError('yt-dlp download returned nothing for $url');
    }
    return YtdlpDownloadResult.fromMap(map);
  }

  /// Kills the yt-dlp process behind a download. Without this the queue only
  /// stops showing progress while the file keeps arriving.
  Future<bool> cancelDownload(String taskId) async {
    if (isDesktop) {
      return false;
    }
    try {
      final bool? killed =
          await _channel.invokeMethod<bool>('cancelDownload', <String, dynamic>{'taskId': taskId});
      return killed ?? false;
    } on MissingPluginException {
      return false;
    }
  }
}


/// Desktop yt-dlp: the same extraction rules as the Android bridge, but the
/// binary is a real executable shipped beside the app.
class DesktopYtdlp {
  DesktopYtdlp._();

  static final DesktopYtdlp instance = DesktopYtdlp._();

  static const String _videoSelector = 'bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/bv*+ba/b';
  static const String _audioSelector = 'ba[ext=m4a]/ba/b';

  final StreamController<YtdlpProgress> _progress =
      StreamController<YtdlpProgress>.broadcast();
  String? _binary;
  String _version = '';

  Stream<YtdlpProgress> get progress => _progress.stream;

  /// The binary ships next to the app; JOETUBE_YTDLP overrides it for tests.
  String binaryPath() {
    if (_binary != null) {
      return _binary!;
    }
    final String override = Platform.environment['JOETUBE_YTDLP'] ?? '';
    if (override.isNotEmpty) {
      _binary = override;
      return _binary!;
    }
    final String exeDir = File(Platform.resolvedExecutable).parent.path;
    final String name = Platform.isWindows ? 'yt-dlp.exe' : 'yt-dlp';
    final List<String> candidates = <String>[
      '$exeDir${Platform.pathSeparator}$name',
      '$exeDir${Platform.pathSeparator}data${Platform.pathSeparator}$name',
    ];
    for (final String candidate in candidates) {
      if (File(candidate).existsSync()) {
        _binary = candidate;
        return _binary!;
      }
    }
    _binary = name; // fall back to PATH
    return _binary!;
  }

  /// The live yt-dlp processes, so they can be killed when the app goes away
  /// instead of finishing a download nobody is waiting for.
  final Set<Process> _live = <Process>{};

  /// Kills every running yt-dlp process. Called when the app is closed.
  void killRunning() {
    for (final Process process in _live.toList()) {
      try {
        process.kill(ProcessSignal.sigkill);
      } catch (error) {
        AppLogger.instance.warning('Could not stop yt-dlp ${process.pid}', error);
      }
    }
    _live.clear();
  }

  Future<ProcessResult> _run(
    List<String> args, {
    void Function(String line)? onLine,
    Duration timeout = const Duration(minutes: 10),
  }) async {
    final String bin = binaryPath();
    AppLogger.instance.info('yt-dlp run: $bin ${args.join(' ')}');
    if (onLine == null) {
      final Process process = await Process.start(bin, args);
      _live.add(process);
      try {
        final StringBuffer out = StringBuffer();
        final StringBuffer err = StringBuffer();
        final Future<void> outDone = process.stdout.transform(utf8.decoder).forEach(out.write);
        final Future<void> errDone = process.stderr.transform(utf8.decoder).forEach(err.write);
        final int code = await process.exitCode.timeout(timeout, onTimeout: () {
          AppLogger.instance.warning('yt-dlp timed out after $timeout, stopping it');
          process.kill(ProcessSignal.sigkill);
          return -1;
        });
        await outDone;
        await errDone;
        AppLogger.instance.info('yt-dlp exit=$code stderr=${err.toString().trim()}');
        return ProcessResult(process.pid, code, out.toString(), err.toString());
      } finally {
        _live.remove(process);
      }
    }
    final Process process = await Process.start(bin, args);
    _live.add(process);
    final StringBuffer out = StringBuffer();
    final StringBuffer err = StringBuffer();
    final Future<void> outDone = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((String line) {
      out.writeln(line);
      onLine(line);
    }).asFuture<void>();
    final Future<void> errDone = process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((String line) {
      err.writeln(line);
      onLine(line);
    }).asFuture<void>();
    int code;
    try {
      code = await process.exitCode.timeout(timeout, onTimeout: () {
        AppLogger.instance.warning('yt-dlp timed out after $timeout, stopping it');
        process.kill(ProcessSignal.sigkill);
        return -1;
      });
    } finally {
      _live.remove(process);
    }
    await outDone;
    await errDone;
    AppLogger.instance.info('yt-dlp exit=$code stderr=${err.toString().trim()}');
    return ProcessResult(process.pid, code, out.toString(), err.toString());
  }

  Future<String> version() async {
    if (_version.isNotEmpty) {
      return _version;
    }
    try {
      final ProcessResult result = await _run(<String>['--version']);
      _version = (result.stdout as String).trim();
    } catch (error) {
      AppLogger.instance.error('yt-dlp version failed', error);
      _version = 'unavailable';
    }
    return _version;
  }

  Future<YtdlpVideo> extract(String url, {bool audioOnly = false}) async {
    final StringBuffer report = StringBuffer();
    report.writeln('yt-dlp ${await version()}');
    final List<List<String>> attempts = <List<String>>[
      <String>['-f', audioOnly ? _audioSelector : 'b[ext=mp4]/b'],
      <String>['-f', audioOnly ? _audioSelector : _videoSelector],
      <String>[],
    ];
    String lastError = 'no attempt ran';
    for (final List<String> extra in attempts) {
      // Everything after "--" is a positional argument, so the link goes last:
      // an option placed after it would be read as another URL.
      final List<String> args = <String>[
        '--force-ipv4',
        '--socket-timeout',
        '15',
        '--no-playlist',
        '--no-warnings',
        '--no-mtime',
        '--no-cache-dir',
        '-J',
        ...extra,
        '--',
        UrlGuard.requireAllowed(url),
      ];
      final ProcessResult result = await _run(args);
      final String out = (result.stdout as String).trim();
      final String err = (result.stderr as String).trim();
      if (result.exitCode != 0 || out.isEmpty) {
        report.writeln('--- ${extra.join(' ')} exit=${result.exitCode}\n$err');
        lastError = err.isEmpty ? 'exit=${result.exitCode}' : err;
        continue;
      }
      Map<String, dynamic> info;
      try {
        info = jsonDecode(out) as Map<String, dynamic>;
      } catch (error) {
        report.writeln('--- ${extra.join(' ')} unparseable json');
        lastError = 'unparseable yt-dlp output';
        continue;
      }
      final List<String>? picked = _pickStreams(info, audioOnly);
      if (picked == null) {
        report.writeln('--- ${extra.join(' ')} no stream url');
        lastError = 'no playable format in yt-dlp output';
        continue;
      }
      return _video(info, picked[0], picked.length > 1 ? picked[1] : '', url);
    }
    throw StateError('$lastError\n\n$report');
  }

  List<String>? _pickStreams(Map<String, dynamic> info, bool audioOnly) {
    final String direct = (info['url'] ?? '').toString();
    if (direct.isNotEmpty) {
      return <String>[direct];
    }
    final List<dynamic> requested = (info['requested_formats'] as List<dynamic>?) ?? <dynamic>[];
    String video = '';
    String audio = '';
    for (final dynamic raw in requested) {
      final Map<String, dynamic> f = raw as Map<String, dynamic>;
      final String u = (f['url'] ?? '').toString();
      if (u.isEmpty) {
        continue;
      }
      final bool hasVideo = (f['vcodec'] ?? 'none').toString() != 'none';
      if (hasVideo && video.isEmpty) {
        video = u;
      } else if (!hasVideo && audio.isEmpty) {
        audio = u;
      }
    }
    if (video.isNotEmpty) {
      return <String>[video, audio];
    }
    if (audio.isNotEmpty && audioOnly) {
      return <String>[audio];
    }
    final List<dynamic> formats = (info['formats'] as List<dynamic>?) ?? <dynamic>[];
    String bestMuxed = '';
    int bestMuxedScore = -1;
    String bestVideo = '';
    int bestVideoScore = -1;
    String bestAudio = '';
    double bestAudioScore = -1;
    for (final dynamic raw in formats) {
      final Map<String, dynamic> f = raw as Map<String, dynamic>;
      final String u = (f['url'] ?? '').toString();
      if (u.isEmpty) {
        continue;
      }
      final bool hasVideo = (f['vcodec'] ?? 'none').toString() != 'none';
      final bool hasAudio = (f['acodec'] ?? 'none').toString() != 'none';
      final int height = (f['height'] as num?)?.toInt() ?? 0;
      final double tbr = (f['tbr'] as num?)?.toDouble() ?? 0;
      if (hasVideo && hasAudio) {
        if (height > bestMuxedScore) {
          bestMuxedScore = height;
          bestMuxed = u;
        }
      } else if (hasVideo) {
        if (height > bestVideoScore) {
          bestVideoScore = height;
          bestVideo = u;
        }
      } else if (hasAudio) {
        if (tbr > bestAudioScore) {
          bestAudioScore = tbr;
          bestAudio = u;
        }
      }
    }
    if (audioOnly) {
      return bestAudio.isEmpty ? null : <String>[bestAudio];
    }
    if (bestMuxed.isNotEmpty) {
      return <String>[bestMuxed];
    }
    if (bestVideo.isNotEmpty) {
      return <String>[bestVideo, bestAudio];
    }
    return null;
  }

  YtdlpVideo _video(Map<String, dynamic> info, String streamUrl, String audioUrl, String url) {
    String thumbnail = (info['thumbnail'] ?? '').toString();
    if (thumbnail.isEmpty) {
      final List<dynamic> thumbs = (info['thumbnails'] as List<dynamic>?) ?? <dynamic>[];
      if (thumbs.isNotEmpty) {
        thumbnail = ((thumbs.last as Map<String, dynamic>)['url'] ?? '').toString();
      }
    }
    return YtdlpVideo.fromMap(<String, dynamic>{
      'url': streamUrl,
      'audioUrl': audioUrl,
      'httpHeaders': (info['http_headers'] is Map) ? info['http_headers'] : <String, String>{},
      'id': (info['id'] ?? '').toString(),
      'title': (info['title'] ?? '').toString(),
      'uploader': (info['uploader'] ?? info['channel'] ?? '').toString(),
      'durationSeconds': (info['duration'] as num?)?.toDouble() ?? 0,
      'thumbnail': thumbnail,
      'ext': (info['ext'] ?? 'mp4').toString(),
      'filesize': (info['filesize'] as num?)?.toInt() ??
          (info['filesize_approx'] as num?)?.toInt() ??
          0,
      'ageLimit': (info['age_limit'] as num?)?.toInt() ?? 0,
      'isLive': info['is_live'] == true,
      'webpageUrl': (info['webpage_url'] ?? url).toString(),
      'description': (info['description'] ?? '').toString(),
    });
  }

  Future<List<YtdlpVideo>> search(String query, {int limit = 20}) async {
    final ProcessResult result = await _run(<String>[
      'ytsearch$limit:$query',
      '--flat-playlist',
      '--no-warnings',
      '-J',
    ]);
    final String out = (result.stdout as String).trim();
    if (result.exitCode != 0 || out.isEmpty) {
      throw StateError(
        'yt-dlp search failed: exit=${result.exitCode} out=${out.length}B stderr=${(result.stderr as String).trim()}',
      );
    }
    final Map<String, dynamic> info = jsonDecode(out) as Map<String, dynamic>;
    final List<dynamic> entries = (info['entries'] as List<dynamic>?) ?? <dynamic>[];
    final List<YtdlpVideo> videos = <YtdlpVideo>[];
    for (final dynamic raw in entries) {
      final Map<String, dynamic> entry = raw as Map<String, dynamic>;
      final String id = (entry['id'] ?? '').toString();
      final String page = (entry['url'] ?? entry['webpage_url'] ?? '').toString();
      videos.add(_video(entry, '', '', page.isNotEmpty
          ? page
          : 'https://www.youtube.com/watch?v=$id'));
    }
    return videos;
  }

  Future<YtdlpDownloadResult> download(
    String url,
    String directory, {
    bool audioOnly = false,
    bool playlist = false,
    String? taskId,
  }) async {
    final String template = '$directory${Platform.pathSeparator}%(title).80s [%(id)s].%(ext)s';
    final List<String> args = <String>[
      '--force-ipv4',
      '--socket-timeout',
      '15',
      // A playlist link downloads the whole list only when the user asked for
      // it; otherwise one video, as before.
      if (!playlist) '--no-playlist',
      '--no-warnings',
      '--no-mtime',
      '-f',
      audioOnly ? _audioSelector : _videoSelector,
      '-o',
      template,
      '--newline',
      '--',
      UrlGuard.requireAllowed(url),
    ];
    String destination = '';
    final ProcessResult result = await _run(args, onLine: (String line) {
      final RegExpMatch? match = RegExp(r'\[download\]\s+(\d+(?:\.\d+)?)%').firstMatch(line);
      if (match != null) {
        _progress.add(YtdlpProgress(
          url: url,
          percent: double.tryParse(match.group(1) ?? '') ?? 0,
          etaSeconds: 0,
        ));
      }
      if (line.contains('Destination:')) {
        destination = line.split('Destination:').last.trim();
      }
      final RegExpMatch? merge = RegExp(r'Merging formats into "(.+)"').firstMatch(line);
      if (merge != null) {
        destination = merge.group(1) ?? destination;
      }
    });
    final String out = (result.stdout as String).trim();
    final String err = (result.stderr as String).trim();
    String publicPath = '';
    if (result.exitCode == 0 && destination.isNotEmpty && File(destination).existsSync()) {
      publicPath = _copyToDownloads(destination);
    }
    return YtdlpDownloadResult(
      exitCode: result.exitCode,
      path: destination,
      publicPath: publicPath,
      output: out.length > 800 ? out.substring(out.length - 800) : out,
      error: err,
    );
  }

  /// Desktop already writes into a real folder; also drop a copy in the user's
  /// Downloads folder so it is where people look for it.
  String _copyToDownloads(String source) {
    try {
      final String home = Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ?? '';
      if (home.isEmpty) {
        return '';
      }
      final Directory target = Directory(
          '$home${Platform.pathSeparator}Downloads${Platform.pathSeparator}JoeTube');
      target.createSync(recursive: true);
      final File file = File(source);
      final String name = file.uri.pathSegments.last;
      final File copy = File('${target.path}${Platform.pathSeparator}$name');
      file.copySync(copy.path);
      return copy.path;
    } catch (error) {
      AppLogger.instance.warning('could not copy the download to Downloads: $error');
      return '';
    }
  }

  Future<String> probe(String url) async {
    final StringBuffer report = StringBuffer();
    report.writeln('version=${await version()}');
    report.writeln('binary=${binaryPath()}');
    report.writeln('url=$url');
    final List<List<String>> attempts = <List<String>>[
      <String>['-f', 'b[ext=mp4]/b'],
      <String>['-f', _videoSelector],
      <String>[],
    ];
    for (final List<String> extra in attempts) {
      final Stopwatch watch = Stopwatch()..start();
      final ProcessResult result = await _run(<String>[
        '--force-ipv4',
        '--socket-timeout',
        '15',
        '--no-playlist',
        '--no-warnings',
        '-J',
        ...extra,
        '--',
        UrlGuard.requireAllowed(url),
      ]);
      watch.stop();
      final String out = (result.stdout as String).trim();
      bool stream = false;
      if (result.exitCode == 0 && out.isNotEmpty) {
        try {
          final Map<String, dynamic> info = jsonDecode(out) as Map<String, dynamic>;
          stream = _pickStreams(info, false) != null;
        } catch (_) {
          stream = false;
        }
      }
      report.writeln('=== ${extra.join(' ')} exit=${result.exitCode} '
          'ms=${watch.elapsedMilliseconds} stream=${stream ? 'yes' : 'no'}');
      final String err = (result.stderr as String).trim();
      if (err.isNotEmpty) {
        report.writeln(err.length > 1200 ? err.substring(0, 1200) : err);
      }
    }
    return report.toString();
  }
}
