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
