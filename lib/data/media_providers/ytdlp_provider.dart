import '../../core/localization/app_locale.dart';
import '../../domain/entities/media_format.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/source_analysis.dart';
import 'media_source_provider.dart';

/// The sites yt-dlp supports that are not YouTube: Instagram, TikTok, Facebook
/// and a few others. Nothing here promises a download will succeed — some posts
/// are private or need a login — but the app lets yt-dlp try and reports what it
/// actually says instead of refusing the link by policy.
class YtdlpProvider implements MediaSourceProvider {
  const YtdlpProvider();

  static const Map<String, String> _hosts = <String, String>{
    'instagram.com': 'Instagram',
    'instagr.am': 'Instagram',
    'tiktok.com': 'TikTok',
    'vm.tiktok.com': 'TikTok',
    'facebook.com': 'Facebook',
    'fb.watch': 'Facebook',
    'fb.com': 'Facebook',
    'twitter.com': 'X',
    'x.com': 'X',
    'vimeo.com': 'Vimeo',
    'dailymotion.com': 'Dailymotion',
    'dai.ly': 'Dailymotion',
    'reddit.com': 'Reddit',
    'redd.it': 'Reddit',
    'twitch.tv': 'Twitch',
    'soundcloud.com': 'SoundCloud',
  };

  @override
  String get id => 'ytdlp';

  @override
  String get name => 'yt-dlp';

  /// Below YouTube (1) and above the direct-link providers (100).
  @override
  int get priority => 10;

  @override
  bool get supportsDownload => true;

  String? siteFor(Uri uri) {
    final String host = uri.host.toLowerCase();
    for (final MapEntry<String, String> entry in _hosts.entries) {
      if (host == entry.key || host.endsWith('.${entry.key}')) {
        return entry.value;
      }
    }
    return null;
  }

  @override
  bool canHandle(Uri uri) => siteFor(uri) != null;

  @override
  Future<SourceAnalysis> analyze(String url) async {
    final Uri uri = Uri.parse(url);
    final String site = siteFor(uri) ?? 'This site';
    return SourceAnalysis(
      url: url,
      providerId: id,
      providerName: site,
      isSupported: true,
      isDownloadPermitted: true,
      title: '$site link',
      author: site,
      kind: MediaKind.video,
      formats: const <MediaFormat>[
        MediaFormat(id: 'best', label: AppLocale.t('quality.best'), container: 'mp4', note: 'yt-dlp'),
        MediaFormat(id: 'audio', label: AppLocale.t('quality.audioOnly'), container: 'm4a', isAudioOnly: true, note: 'yt-dlp'),
      ],
      messageKey: 'downloads.ytdlpNote',
    );
  }
}
