import 'dart:async';

import 'package:flutter/services.dart';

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
    required this.ext,
    required this.filesize,
    required this.ageLimit,
    required this.isLive,
    required this.description,
  });

  final String id;
  final String title;
  final String uploader;
  final double durationSeconds;
  final String thumbnail;
  final String webpageUrl;
  final String streamUrl;
  final String audioUrl;
  final String ext;
  final int filesize;
  final int ageLimit;
  final bool isLive;
  final String description;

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
      ext: (map['ext'] ?? 'mp4').toString(),
      filesize: (map['filesize'] as num?)?.toInt() ?? 0,
      ageLimit: (map['ageLimit'] as num?)?.toInt() ?? 0,
      isLive: map['isLive'] == true,
      description: (map['description'] ?? '').toString(),
    );
  }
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
  YtdlpService({MethodChannel? channel, EventChannel? progress})
      : _channel = channel ?? const MethodChannel('joetube/ytdlp'),
        _progressChannel = progress ?? const EventChannel('joetube/ytdlp/progress');

  final MethodChannel _channel;
  final EventChannel _progressChannel;

  Stream<YtdlpProgress>? _progressStream;

  Stream<YtdlpProgress> get progress {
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
    final String? value = await _channel.invokeMethod<String>('version');
    return value ?? '';
  }

  Future<YtdlpVideo> extract(String url, {bool audioOnly = false}) async {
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
    final String? value = await _channel.invokeMethod<String>('probe', <String, dynamic>{'url': url});
    return value ?? '';
  }

  Future<List<YtdlpVideo>> search(String query, {int limit = 20}) async {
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

  Future<YtdlpDownloadResult> download(String url, String directory, {bool audioOnly = false}) async {
    final Map<dynamic, dynamic>? map =
        await _channel.invokeMethod<Map<dynamic, dynamic>>('download', <String, dynamic>{
      'url': url,
      'dir': directory,
      'audioOnly': audioOnly,
    });
    if (map == null) {
      throw StateError('yt-dlp download returned nothing for $url');
    }
    return YtdlpDownloadResult.fromMap(map);
  }
}
