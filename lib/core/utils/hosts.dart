/// Host checks that cannot be fooled by a domain that merely ends with the name.
///
/// `endsWith('youtube.com')` also matches `evilyoutube.com`; a dot before the
/// domain is what makes it a subdomain.
bool isHostOrSubdomain(String host, String domain) {
  final String h = host.toLowerCase();
  final String d = domain.toLowerCase();
  return h == d || h.endsWith('.$d');
}

/// YouTube in all the spellings the app accepts, matched properly.
bool isYoutubeHost(String host) =>
    isHostOrSubdomain(host, 'youtube.com') ||
    isHostOrSubdomain(host, 'youtu.be') ||
    isHostOrSubdomain(host, 'youtube-nocookie.com');

/// True when a link would play inside YouTube's own player, which is where the
/// ads are. Such a link belongs in the app's player, on the direct stream.
bool isYoutubeWatchPage(String url) {
  final Uri? uri = Uri.tryParse(url);
  if (uri == null || !isYoutubeHost(uri.host)) {
    return false;
  }
  final String host = uri.host.toLowerCase();
  if (host == 'youtu.be') {
    return true;
  }
  final String path = uri.path.toLowerCase();
  return path == '/watch' ||
      path.startsWith('/shorts/') ||
      path.startsWith('/embed/') ||
      path.startsWith('/live/');
}
