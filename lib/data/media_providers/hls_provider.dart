import 'dart:io';

import '../../domain/entities/media_format.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/source_analysis.dart';
import 'media_source_provider.dart';

/// HLS manifests. Joe Tube downloads the segments the source publishes when the
/// manifest is clear; an encrypted manifest (EXT-X-KEY with a key URI) is
/// reported as protected and never touched.
class HlsProvider implements MediaSourceProvider {
  const HlsProvider();

  @override
  String get id => 'hls';

  @override
  String get name => 'HLS stream';

  @override
  int get priority => 10;

  @override
  bool get supportsDownload => true;

  @override
  bool canHandle(Uri uri) => uri.path.toLowerCase().endsWith('.m3u8');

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
      final HlsManifest manifest = HlsManifest.parse(body);
      if (manifest.isEncrypted) {
        return SourceAnalysis(
          url: url,
          providerId: id,
          providerName: name,
          isSupported: true,
          isDownloadPermitted: false,
          messageKey: 'downloads.notPermitted',
          detail: 'The manifest declares encryption; Joe Tube does not decrypt protected streams.',
        );
      }
      if (manifest.variants.isEmpty && manifest.segmentCount == 0) {
        return SourceAnalysis(
          url: url,
          providerId: id,
          providerName: name,
          isSupported: false,
          isDownloadPermitted: false,
          messageKey: 'downloads.unsupportedSource',
          detail: 'No media playlist entries found.',
        );
      }
      final List<MediaFormat> formats = manifest.variants
          .map((HlsVariant v) => MediaFormat(
                id: 'hls_${v.height ?? 0}_${v.bandwidth}',
                label: v.label,
                container: 'ts',
                height: v.height,
                width: v.width,
                bitrateKbps: v.bandwidth > 0 ? (v.bandwidth / 1000).round() : null,
                url: v.uri,
                note: v.height == null ? 'Variant stream' : null,
              ))
          .toList(growable: false);
      if (formats.isEmpty) {
        formats.add(MediaFormat(
          id: 'hls_media',
          label: 'Stream (${manifest.segmentCount} segments)',
          container: 'ts',
          url: url,
          note: 'Segments are fetched one by one.',
        ));
      }
      return SourceAnalysis(
        url: url,
        providerId: id,
        providerName: name,
        isSupported: true,
        isDownloadPermitted: true,
        title: manifest.title ?? Uri.parse(url).pathSegments.last,
        author: Uri.parse(url).host,
        formats: formats,
        kind: MediaKind.video,
        httpStatus: response.statusCode,
        supportsResume: true,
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
}

class HlsVariant {
  const HlsVariant({required this.uri, required this.bandwidth, this.width, this.height});

  final String uri;
  final int bandwidth;
  final int? width;
  final int? height;

  String get label {
    if (height != null) {
      return '${height}p';
    }
    if (bandwidth > 0) {
      return '${(bandwidth / 1000).round()} kbps';
    }
    return 'Variant';
  }
}

class HlsManifest {
  const HlsManifest({
    required this.variants,
    required this.segmentCount,
    required this.isEncrypted,
    this.title,
    this.targetDuration,
  });

  final List<HlsVariant> variants;
  final int segmentCount;
  final bool isEncrypted;
  final String? title;
  final int? targetDuration;

  bool get isMaster => variants.isNotEmpty;

  static HlsManifest parse(String body, {String? baseUri}) {
    final List<String> lines = body
        .split('\n')
        .map((String line) => line.trim())
        .where((String line) => line.isNotEmpty)
        .toList(growable: false);
    final List<HlsVariant> variants = <HlsVariant>[];
    int segments = 0;
    bool encrypted = false;
    String? title;
    int? target;
    int bandwidth = 0;
    int? width;
    int? height;

    for (final String line in lines) {
      if (line.startsWith('#EXT-X-STREAM-INF')) {
        final Map<String, String> attrs = _attributes(line);
        bandwidth = int.tryParse(attrs['BANDWIDTH'] ?? '') ?? 0;
        final String? resolution = attrs['RESOLUTION'];
        if (resolution != null && resolution.contains('x')) {
          final List<String> parts = resolution.split('x');
          width = int.tryParse(parts.first);
          height = int.tryParse(parts.last);
        }
      } else if (line.startsWith('#EXT-X-KEY')) {
        final Map<String, String> attrs = _attributes(line);
        final String? method = attrs['METHOD'];
        if (method != null && method.toUpperCase() != 'NONE') {
          encrypted = true;
        }
      } else if (line.startsWith('#EXT-X-MEDIA-SEQUENCE') || line.startsWith('#EXT-X-VERSION')) {
        continue;
      } else if (line.startsWith('#EXT-X-TARGETDURATION')) {
        final String value = line.split(':').last;
        target = int.tryParse(value);
      } else if (line.startsWith('#EXTINF')) {
        segments++;
      } else if (line.startsWith('#PLAYLIST:')) {
        title = line.substring('#PLAYLIST:'.length).trim();
      } else if (!line.startsWith('#')) {
        final String absolute = _absolute(line, baseUri);
        if (bandwidth > 0) {
          variants.add(HlsVariant(uri: absolute, bandwidth: bandwidth, width: width, height: height));
          bandwidth = 0;
          width = null;
          height = null;
        }
      }
    }
    return HlsManifest(
      variants: variants,
      segmentCount: segments,
      isEncrypted: encrypted,
      title: title,
      targetDuration: target,
    );
  }

  static Map<String, String> _attributes(String line) {
    final Map<String, String> out = <String, String>{};
    final int colon = line.indexOf(':');
    if (colon < 0) {
      return out;
    }
    final String rest = line.substring(colon + 1);
    final RegExp regExp = RegExp(r'([A-Z0-9-]+)=("[^"]*"|[^,]*)');
    for (final RegExpMatch match in regExp.allMatches(rest)) {
      final String key = match.group(1) ?? '';
      String value = match.group(2) ?? '';
      if (value.startsWith('"') && value.endsWith('"')) {
        value = value.substring(1, value.length - 1);
      }
      out[key] = value;
    }
    return out;
  }

  static String _absolute(String value, String? baseUri) {
    if (baseUri == null) {
      return value;
    }
    final Uri? base = Uri.tryParse(baseUri);
    final Uri? ref = Uri.tryParse(value);
    if (base == null || ref == null) {
      return value;
    }
    return base.resolveUri(ref).toString();
  }
}
