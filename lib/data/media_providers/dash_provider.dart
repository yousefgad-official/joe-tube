import 'dart:io';

import '../../domain/entities/media_format.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/source_analysis.dart';
import 'media_source_provider.dart';

/// MPEG-DASH manifests. Only representations that point at a single file are
/// offered for download; segmented or protected manifests are reported as not
/// downloadable instead of pretending.
class DashProvider implements MediaSourceProvider {
  const DashProvider();

  @override
  String get id => 'dash';

  @override
  String get name => 'DASH stream';

  @override
  int get priority => 11;

  @override
  bool get supportsDownload => true;

  @override
  bool canHandle(Uri uri) => uri.path.toLowerCase().endsWith('.mpd');

  @override
  Future<SourceAnalysis> analyze(String url) async {
    final HttpClient client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final HttpClientRequest request = await client.getUrl(Uri.parse(url));
      final HttpClientResponse response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 400) {
        return SourceAnalysis(
          url: url,
          providerId: id,
          providerName: name,
          isSupported: true,
          isDownloadPermitted: false,
          httpStatus: response.statusCode,
          messageKey: 'downloads.unsupportedSource',
        );
      }
      final String body = await response.transform(const SystemEncoding().decoder).join();
      final bool protectedStream = body.contains('ContentProtection');
      final List<MediaFormat> formats = _representations(body, url);
      if (protectedStream || formats.isEmpty) {
        return SourceAnalysis(
          url: url,
          providerId: id,
          providerName: name,
          isSupported: true,
          isDownloadPermitted: false,
          messageKey: 'downloads.notPermitted',
          detail: protectedStream
              ? 'The manifest declares ContentProtection (DRM); Joe Tube does not decrypt it.'
              : 'No single-file representation found in this manifest.',
          httpStatus: response.statusCode,
        );
      }
      return SourceAnalysis(
        url: url,
        providerId: id,
        providerName: name,
        isSupported: true,
        isDownloadPermitted: true,
        title: Uri.parse(url).pathSegments.last,
        author: Uri.parse(url).host,
        formats: formats,
        kind: MediaKind.video,
        httpStatus: response.statusCode,
        // A DASH manifest says nothing about byte ranges; claiming resume
        // would make the engine jump to a position the server cannot serve.
        supportsResume: response.headers.value('accept-ranges') == 'bytes',
      );
    } catch (error) {
      return SourceAnalysis(
        url: url,
        providerId: id,
        providerName: name,
        isSupported: false,
        isDownloadPermitted: false,
        messageKey: 'downloads.unsupportedSource',
        detail: '$error',
      );
    } finally {
      client.close(force: true);
    }
  }

  List<MediaFormat> _representations(String body, String manifestUrl) {
    final List<MediaFormat> out = <MediaFormat>[];
    final RegExp repExp = RegExp(r'<Representation\b([^>]*)>(.*?)</Representation>', dotAll: true);
    for (final RegExpMatch match in repExp.allMatches(body)) {
      final String attrs = match.group(1) ?? '';
      final String inner = match.group(2) ?? '';
      final String id = _attr(attrs, 'id') ?? 'rep';
      final String? bandwidth = _attr(attrs, 'bandwidth');
      final String? width = _attr(attrs, 'width');
      final String? height = _attr(attrs, 'height');
      final String mime = _attr(attrs, 'mimeType') ?? '';
      final String? baseUrl = RegExp(r'<BaseURL>([^<]+)</BaseURL>').firstMatch(inner)?.group(1);
      if (baseUrl == null) {
        continue;
      }
      final bool audio = mime.startsWith('audio/');
      out.add(MediaFormat(
        id: 'dash_$id',
        label: audio ? 'Audio ${bandwidth ?? ''}'.trim() : '${height ?? '?'}p',
        container: mime.contains('webm') ? 'webm' : (audio ? 'm4a' : 'mp4'),
        width: int.tryParse(width ?? ''),
        height: int.tryParse(height ?? ''),
        bitrateKbps: bandwidth == null ? null : (int.tryParse(bandwidth) ?? 0) ~/ 1000,
        url: Uri.parse(manifestUrl).resolve(baseUrl).toString(),
        isAudioOnly: audio,
        note: 'Single-file representation',
      ));
    }
    return out;
  }

  String? _attr(String attrs, String name) {
    final RegExpMatch? match = RegExp('$name="([^"]*)"').firstMatch(attrs);
    return match?.group(1);
  }
}
