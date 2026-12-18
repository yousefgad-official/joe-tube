import '../../core/utils/validators.dart';
import '../../domain/entities/media_format.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/source_analysis.dart';
import 'media_source_provider.dart';

/// YouTube links are downloaded with yt-dlp, the same tool the player and search
/// use. Nothing here decides that YouTube is off limits: when a particular video
/// cannot be fetched (age gate, members only, DRM, bot check) yt-dlp's own
/// reason is what the user is told.
class YoutubeProvider implements MediaSourceProvider {
  const YoutubeProvider();

  @override
  String get id => 'youtube';

  @override
  String get name => 'YouTube (official player)';

  @override
  int get priority => 1;

  @override
  bool get supportsDownload => true;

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
      isDownloadPermitted: true,
      title: videoId == null ? 'YouTube playlist' : 'YouTube video $videoId',
      author: 'YouTube',
      kind: MediaKind.video,
      youtubeId: videoId,
      // yt-dlp picks the actual streams; these are the two choices a person
      // makes, not a quality list we would have to resolve up front.
      formats: const <MediaFormat>[
        MediaFormat(
          id: 'best',
          label: 'أفضل جودة متاحة',
          container: 'mp4',
          note: 'yt-dlp',
        ),
        MediaFormat(
          id: 'audio',
          label: 'صوت فقط',
          container: 'm4a',
          isAudioOnly: true,
          note: 'yt-dlp',
        ),
      ],
      messageKey: 'downloads.youtubeNote',
      detail: playlistId == null ? null : 'playlist: $playlistId',
    );
  }
}
