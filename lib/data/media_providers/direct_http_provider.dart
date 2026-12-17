import 'dart:io';

import '../../core/constants/app_constants.dart';
import '../../core/utils/validators.dart';
import '../../domain/entities/media_format.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/source_analysis.dart';
import 'media_source_provider.dart';

/// Direct file URLs: mp4, webm, mkv, mov and audio containers served with a
/// normal HTTP response. This is the widest supported source and the one the
/// download engine is built around.
class DirectHttpProvider implements MediaSourceProvider {
  const DirectHttpProvider({this.clientFactory = _defaultClient});

  final HttpClient Function() clientFactory;

  static HttpClient _defaultClient() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..userAgent = 'JoeTube/2.0 (Flutter; media library)';

  @override
  String get id => 'direct_http';

  @override
  String get name => 'Direct link';

  @override
  int get priority => 100;

  @override
  bool get supportsDownload => true;

  @override
  bool canHandle(Uri uri) {
    if (!Validators.isSafeRemoteUrl(uri.toString())) {
      return false;
    }
    final String path = uri.path.toLowerCase();
    if (path.endsWith('.m3u8') || path.endsWith('.mpd')) {
      return false;
    }
    return true;
  }

  @override
  Future<SourceAnalysis> analyze(String url) async {
    final Uri uri = Uri.parse(url.trim());
    final HttpClient client = clientFactory();
    try {
      _Probe probe = await _probe(client, uri, useHead: true);
      if (!probe.ok) {
        probe = await _probe(client, uri, useHead: false);
      }
      if (!probe.ok) {
        return SourceAnalysis(
          url: url,
          providerId: id,
          providerName: name,
          isSupported: true,
          isDownloadPermitted: false,
          httpStatus: probe.statusCode,
          messageKey: 'downloads.unsupportedSource',
          detail: probe.error,
        );
      }

      final String mime = probe.contentType;
      final bool isAudio = mime.startsWith('audio/');
      final bool isVideo = mime.startsWith('video/');
      final String extension = Validators.extensionOf(uri.path);
      final bool knownContainer = AppConstants.supportedVideoContainers.contains(extension) ||
          AppConstants.supportedAudioContainers.contains(extension);

      if (!isAudio && !isVideo && !knownContainer) {
        return SourceAnalysis(
          url: url,
          providerId: id,
          providerName: name,
          isSupported: false,
          isDownloadPermitted: false,
          httpStatus: probe.statusCode,
          messageKey: 'downloads.unsupportedSource',
          detail: 'content-type: ${mime.isEmpty ? 'unknown' : mime}',
        );
      }

      final String container = extension.isNotEmpty
          ? extension
          : (mime.split('/').length == 2 ? mime.split('/').last : 'bin');
      final int? bitrate = _bitrateFrom(probe.contentLength, probe.durationMs);

      final MediaFormat format = MediaFormat(
        id: 'original',
        label: isAudio ? 'Original audio' : 'Original quality',
        container: container,
        sizeBytes: probe.contentLength,
        bitrateKbps: bitrate,
        audioCodec: isAudio ? mime : null,
        videoCodec: isVideo ? mime : null,
        url: url,
        isAudioOnly: isAudio,
        requiresMerge: false,
        note: 'Quality is whatever the server publishes; no re-encoding.',
      );

      return SourceAnalysis(
        url: url,
        providerId: id,
        providerName: name,
        isSupported: true,
        isDownloadPermitted: true,
        title: _titleFrom(uri),
        author: uri.host,
        durationMs: probe.durationMs,
        formats: <MediaFormat>[format],
        kind: isAudio ? MediaKind.audio : MediaKind.video,
        httpStatus: probe.statusCode,
        contentLength: probe.contentLength,
        supportsResume: probe.acceptRanges,
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<_Probe> _probe(HttpClient client, Uri uri, {required bool useHead}) async {
    try {
      final HttpClientRequest request = useHead ? await client.headUrl(uri) : await client.getUrl(uri);
      if (!useHead) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-1');
      }
      final HttpClientResponse response = await request.close();
      final String type = response.headers.contentType?.mimeType ?? '';
      int length = response.contentLength;
      final String? contentRange = response.headers.value('content-range');
      if (length <= 0 && contentRange != null && contentRange.contains('/')) {
        final String total = contentRange.split('/').last.trim();
        length = int.tryParse(total) ?? -1;
      }
      final bool ranges = response.statusCode == 206 ||
          (response.headers.value('accept-ranges')?.toLowerCase() == 'bytes');
      await response.drain<void>();
      final bool ok = response.statusCode >= 200 && response.statusCode < 400;
      return _Probe(
        ok: ok,
        statusCode: response.statusCode,
        contentType: type,
        contentLength: length > 0 ? length : null,
        acceptRanges: ranges,
        durationMs: null,
      );
    } catch (error) {
      return _Probe(ok: false, statusCode: null, contentType: '', contentLength: null, acceptRanges: false, error: '$error');
    }
  }

  int? _bitrateFrom(int? bytes, int? durationMs) {
    if (bytes == null || durationMs == null || durationMs <= 0) {
      return null;
    }
    return ((bytes * 8) / (durationMs / 1000) / 1000).round();
  }

  String _titleFrom(Uri uri) {
    final String last = uri.pathSegments.isEmpty ? uri.host : uri.pathSegments.last;
    final String decoded = Uri.decodeComponent(last);
    final int dot = decoded.lastIndexOf('.');
    final String base = dot > 0 ? decoded.substring(0, dot) : decoded;
    return base.replaceAll(RegExp(r'[_-]+'), ' ').trim();
  }
}

class _Probe {
  const _Probe({
    required this.ok,
    required this.statusCode,
    required this.contentType,
    required this.contentLength,
    required this.acceptRanges,
    this.durationMs,
    this.error,
  });

  final bool ok;
  final int? statusCode;
  final String contentType;
  final int? contentLength;
  final bool acceptRanges;
  final int? durationMs;
  final String? error;
}
