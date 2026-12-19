import '../../core/localization/app_locale.dart';
import '../../core/utils/validators.dart';
import '../../domain/entities/media_format.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/source_analysis.dart';
import 'media_source_provider.dart';
import '../../core/utils/hosts.dart';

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
    return isYoutubeHost(host);
  }

  @override
  Future<SourceAnalysis> analyze(String url) async {
    final String? videoId = Validators.youtubeVideoId(url);
    final String? playlistId = Validators.youtubePlaylistId(url);
    // A YouTube host is supported even when the id cannot be parsed here:
    // m.youtube.com, music.youtube.com, youtu.be, /shorts, /live and links with
    // si= or t= are all real, and yt-dlp resolves the rest. Refusing them here
    // was the "unsupported source" the user saw on a plain watch link.
    final Uri? uri = Uri.tryParse(url.trim());
    final bool youtubeHost = uri != null && isYoutubeHost(uri.host);
    if (videoId == null && playlistId == null && !youtubeHost) {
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
      title: videoId != null
          ? 'YouTube video $videoId'
          : (playlistId != null ? 'YouTube playlist' : 'YouTube'),
      author: 'YouTube',
      kind: MediaKind.video,
      youtubeId: videoId,
      // yt-dlp picks the actual streams; these are the two choices a person
      // makes, not a quality list we would have to resolve up front.
      formats: <MediaFormat>[
        MediaFormat(
          id: 'best',
          label: AppLocale.t('quality.best'),
          container: 'mp4',
          note: 'yt-dlp',
        ),
        MediaFormat(
          id: 'audio',
          label: AppLocale.t('quality.audioOnly'),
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
