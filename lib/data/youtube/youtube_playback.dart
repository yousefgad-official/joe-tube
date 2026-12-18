import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/validators.dart';

/// Opens YouTube content in the official player.
///
/// No embedded player is used: JOE TUBE either resolves a stream itself or
/// hands the link to the official app/browser, where playback still happens in
/// YouTube's own player.
class YoutubePlayback {
  const YoutubePlayback();

  String? videoIdOf(String urlOrId) => Validators.youtubeVideoId(urlOrId);

  String watchUrl(String videoId) => '${AppConstants.youtubeWatchBase}$videoId';

  Future<bool> openExternally(String videoId) async {
    final Uri uri = Uri.parse(watchUrl(videoId));
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
