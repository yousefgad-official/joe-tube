import 'dart:io';

import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/validators.dart';

/// Opens YouTube content in the official player.
///
/// Android embeds the official IFrame player in a WebView; Windows, where no
/// embedded official player exists, hands the link to the browser so playback
/// still happens in YouTube's own player. No stream is ever extracted.
class YoutubePlayback {
  const YoutubePlayback();

  String? videoIdOf(String urlOrId) => Validators.youtubeVideoId(urlOrId);

  String embedUrl(String videoId, {bool autoplay = true}) {
    final String params = autoplay ? '?enablejsapi=1&playsinline=1&autoplay=1' : '?enablejsapi=1&playsinline=1';
    return '${AppConstants.youtubeEmbedBase}$videoId$params';
  }

  String watchUrl(String videoId) => '${AppConstants.youtubeWatchBase}$videoId';

  bool get supportsEmbeddedPlayer => Platform.isAndroid;

  Future<bool> openExternally(String videoId) async {
    final Uri uri = Uri.parse(watchUrl(videoId));
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
