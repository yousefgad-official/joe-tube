import 'package:flutter/material.dart';

/// One entry in the home page's site grid: the browser shortcut SnapTube-style
/// home pages are built around.
class SiteShortcut {
  const SiteShortcut({
    required this.id,
    required this.label,
    required this.url,
    required this.color,
    required this.glyph,
  });

  final String id;
  final String label;
  final String url;
  final Color color;

  /// A letter or two, drawn on the tile. Joe Tube ships no third-party logos, so
  /// the tile is the site's own initial in its own colour instead of its mark.
  final String glyph;
}

/// The shortcuts themselves: the sites yt-dlp can actually fetch, in the order
/// the user asked for.
const List<SiteShortcut> kSiteShortcuts = <SiteShortcut>[
  SiteShortcut(id: 'youtube', label: 'YouTube', url: 'https://m.youtube.com', color: Color(0xFFE53935), glyph: 'YT'),
  SiteShortcut(id: 'facebook', label: 'Facebook', url: 'https://m.facebook.com', color: Color(0xFF1565C0), glyph: 'f'),
  SiteShortcut(id: 'instagram', label: 'Instagram', url: 'https://www.instagram.com', color: Color(0xFFC13584), glyph: 'IG'),
  SiteShortcut(id: 'tiktok', label: 'TikTok', url: 'https://www.tiktok.com', color: Color(0xFF212121), glyph: 'TT'),
  SiteShortcut(id: 'twitter', label: 'X', url: 'https://x.com', color: Color(0xFF37474F), glyph: 'X'),
  SiteShortcut(id: 'vimeo', label: 'Vimeo', url: 'https://vimeo.com', color: Color(0xFF1AB7EA), glyph: 'V'),
  SiteShortcut(id: 'dailymotion', label: 'Dailymotion', url: 'https://www.dailymotion.com', color: Color(0xFF0066DC), glyph: 'D'),
  SiteShortcut(id: 'reddit', label: 'Reddit', url: 'https://www.reddit.com', color: Color(0xFFFF4500), glyph: 'R'),
  SiteShortcut(id: 'twitch', label: 'Twitch', url: 'https://m.twitch.tv', color: Color(0xFF9146FF), glyph: 'TW'),
  SiteShortcut(id: 'soundcloud', label: 'SoundCloud', url: 'https://m.soundcloud.com', color: Color(0xFFFF5500), glyph: 'SC'),
  SiteShortcut(id: 'whatsapp', label: 'WhatsApp', url: 'https://www.whatsapp.com', color: Color(0xFF25D366), glyph: 'WA'),
];

/// A five-per-row grid of round site tiles with the name under each one, and a
/// final "more" tile that opens the browser on a blank page.
class SiteGrid extends StatelessWidget {
  const SiteGrid({super.key, required this.onOpen, this.sites = kSiteShortcuts});

  final ValueChanged<SiteShortcut> onOpen;
  final List<SiteShortcut> sites;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Wrap(
        spacing: 4,
        runSpacing: 12,
        children: <Widget>[
          for (final SiteShortcut site in sites)
            SizedBox(
              width: (MediaQuery.sizeOf(context).width - 24) / 5,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onOpen(site),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 52,
                      height: 52,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: site.color, shape: BoxShape.circle),
                      child: Text(
                        site.glyph,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      site.label,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(fontSize: 10, height: 1.1),
                    ),
                  ],
                ),
              ),
            ),
          SizedBox(
            width: (MediaQuery.sizeOf(context).width - 24) / 5,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onOpen(
                const SiteShortcut(
                  id: 'more',
                  label: 'More',
                  url: 'https://www.google.com',
                  color: Color(0xFFFFC107),
                  glyph: '+',
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: Color(0xFFFFC107), shape: BoxShape.circle),
                    child: const Icon(Icons.add, color: Colors.black87),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'More',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
