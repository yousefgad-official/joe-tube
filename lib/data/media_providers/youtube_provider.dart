import '../../core/utils/validators.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/source_analysis.dart';
import 'media_source_provider.dart';

/// YouTube links are recognised so the app can open them in the official
/// player. This provider never offers a download: it does not read stream
/// manifests, does not resolve media URLs and does not touch ads or DRM.
class YoutubeProvider implements MediaSourceProvider {
  const YoutubeProvider();

  @override
  String get id => 'youtube';

  @override
  String get name => 'YouTube (official player)';

  @override
  int get priority => 1;

  @override
  bool get supportsDownload => false;

  @override
  bool canHandle(Uri uri) {
    final String host = uri.host.toLowerCase();
    return host.endsWith('youtube.com') || host.endsWith('youtu.be') || host.endsWith('youtube-nocookie.com');
  }

  @override
  Future<SourceAnalysis> analyze(String url) async {
    final String? videoId = Validators.youtubeVideoId(url);
    final String? playlistId = Validators.youtubePlaylistId(url);
    if (videoId == null && playlistId == null) {
      return SourceAnalysis(
        url: url,
        providerId: id,
        providerName: name,
        isSupported: false,
        isDownloadPermitted: false,
        messageKey: 'downloads.unsupportedSource',
      );
    }
    return SourceAnalysis(
      url: url,
      providerId: id,
      providerName: name,
      isSupported: true,
      isDownloadPermitted: false,
      title: videoId == null ? 'YouTube playlist' : 'YouTube video $videoId',
      author: 'YouTube',
      kind: MediaKind.video,
      requiresExternalPlayer: true,
      youtubeId: videoId,
      messageKey: 'player.downloadUnavailable',
      detail: playlistId == null ? null : 'playlist: $playlistId',
    );
  }
}
