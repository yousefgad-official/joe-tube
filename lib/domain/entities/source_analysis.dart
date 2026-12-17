import 'media_format.dart';
import 'media_item.dart';

/// Result of checking a pasted link before anything is downloaded.
class SourceAnalysis {
  const SourceAnalysis({
    required this.url,
    required this.providerId,
    required this.providerName,
    required this.isSupported,
    required this.isDownloadPermitted,
    this.title,
    this.author,
    this.thumbnailUrl,
    this.durationMs,
    this.formats = const <MediaFormat>[],
    this.kind = MediaKind.video,
    this.messageKey,
    this.detail,
    this.requiresExternalPlayer = false,
    this.youtubeId,
    this.httpStatus,
    this.contentLength,
    this.supportsResume = false,
  });

  final String url;
  final String providerId;
  final String providerName;
  final bool isSupported;
  final bool isDownloadPermitted;
  final String? title;
  final String? author;
  final String? thumbnailUrl;
  final int? durationMs;
  final List<MediaFormat> formats;
  final MediaKind kind;
  final String? messageKey;
  final String? detail;
  final bool requiresExternalPlayer;
  final String? youtubeId;
  final int? httpStatus;
  final int? contentLength;
  final bool supportsResume;

  List<MediaFormat> get videoFormats =>
      formats.where((MediaFormat f) => !f.isAudioOnly).toList(growable: false);

  List<MediaFormat> get audioFormats =>
      formats.where((MediaFormat f) => f.isAudioOnly).toList(growable: false);

  bool get hasDownloadableFormats => isDownloadPermitted && formats.isNotEmpty;

  static SourceAnalysis unsupported(String url, String messageKey, {String? detail}) => SourceAnalysis(
        url: url,
        providerId: 'none',
        providerName: 'Unknown',
        isSupported: false,
        isDownloadPermitted: false,
        messageKey: messageKey,
        detail: detail,
      );
}
