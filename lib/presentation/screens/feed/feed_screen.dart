import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../data/ytdlp/ytdlp_service.dart';
import '../../providers/feed_provider.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/text_script.dart';
import '../../widgets/failure_state.dart';
import '../../widgets/media_thumbnail.dart';
import '../../widgets/site_grid.dart';
import '../browser/in_app_browser_screen.dart';
import '../../widgets/quick_download_button.dart';

/// Home feed: a search box, a few starting points, and the results as cards.
/// This is the app's front door now, not a URL field.
class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key, required this.onOpenVideo});

  final void Function(YtdlpVideo video) onOpenVideo;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  final TextEditingController _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final FeedProvider feed = context.read<FeedProvider>();
      if (feed.items.isEmpty && !feed.loading) {
        // Home is Quran. Nothing is suggested and nothing is recommended:
        // anything else only appears when the user searches for it.
        feed.loadHome();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(String value) {
    _controller.text = value;
    context.read<FeedProvider>().search(value);
  }

  /// Any link the extractor understands - YouTube, Facebook, Instagram, TikTok,
  /// a direct file - goes through the same player and the same filter.
  Future<void> _openLink() async {
    final TextEditingController linkController = TextEditingController();
    final String? url = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('افتح رابط'),
        content: TextField(
          controller: linkController,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'https://…'),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(linkController.text.trim()),
            child: const Text('افتح'),
          ),
        ],
      ),
    );
    if (url == null || url.isEmpty || !mounted) {
      return;
    }
    widget.onOpenVideo(
      YtdlpVideo(
        id: '',
        title: url,
        uploader: '',
        durationSeconds: 0,
        thumbnail: '',
        webpageUrl: url,
        streamUrl: '',
        ext: 'mp4',
        filesize: 0,
        ageLimit: 0,
        isLive: false,
        description: '',
      ),
    );
  }

  void _openSite(String url) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => InAppBrowserScreen(initialUrl: url)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final FeedProvider feed = context.watch<FeedProvider>();
    final ThemeData theme = Theme.of(context);
    return SafeArea(
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _controller,
              textInputAction: TextInputAction.search,
              onSubmitted: _submit,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'دوّر',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(28)),
                suffixIcon: IconButton(
                  tooltip: AppLocalizations.of(context).t('a11y.submitSearch'),
                  // The arrow follows the reading direction, so it points left
                  // in Arabic and right in English.
                  icon: Icon(
                    Icons.arrow_forward,
                    textDirection: Directionality.of(context),
                  ),
                  onPressed: () => _submit(_controller.text),
                ),
              ),
            ),
          ),
          // Browser first, like the app this layout follows: the site shortcuts
          // sit right under the search field, and each one opens the in-app
          // browser on that site.
          if (feed.isHome) ...<Widget>[
            const SizedBox(height: 4),
            SiteGrid(onOpen: (SiteShortcut site) => _openSite(site.url)),
            const SizedBox(height: 10),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _openLink,
                icon: const Icon(Icons.link),
                label: const Text('افتح رابط'),
              ),
            ),
          ),
          if (feed.isHome)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'القرآن الكريم',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          if (feed.loading) const LinearProgressIndicator(),
          if (feed.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    feed.items.isEmpty
                        ? feed.error!
                        : 'في نتايج أكتر مش عارف أجيبها دلوقتي.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: feed.items.isEmpty ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (feed.errorDetail.isNotEmpty)
                    TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (BuildContext ctx) => AlertDialog(
                          title: const Text('تفاصيل'),
                          content: SingleChildScrollView(child: SelectableText(feed.errorDetail)),
                          actions: <Widget>[
                            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إغلاق')),
                          ],
                        ),
                      ),
                      child: const Text('تفاصيل'),
                    ),
                ],
              ),
            ),
          Expanded(
            child: feed.error != null && feed.items.isEmpty && !feed.loading
                ? FailureState(
                    message: feed.error!,
                    details: feed.errorDetail,
                    onRetry: () => feed.loadHome(),
                  )
                : feed.items.isEmpty && !feed.loading
                ? Center(
                    child: Text(
                      feed.isHome ? 'مفيش نتائج' : 'دوّر على فيديو', 
                      style: theme.textTheme.bodyLarge,
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: feed.items.length,
                    itemBuilder: (BuildContext context, int index) {
                      final YtdlpVideo video = feed.items[index];
                      return ListTile(
                        leading: NetworkThumbnail(
                          url: video.thumbnail,
                          width: 96,
                          height: 54,
                          radius: 6,
                          placeholder: const SizedBox(width: 96, height: 54),
                        ),
                        title: Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          <String>[
                            if (_sourceLabel(video.uploader).isNotEmpty) _sourceLabel(video.uploader),
                            if (video.durationSeconds > 0) Formatters.duration(video.duration),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: QuickDownloadButton(url: video.webpageUrl, title: video.title),
                        onTap: () => widget.onOpenVideo(video),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  /// Source names come from the site as Latin text. On an Arabic screen they
  /// are shown in Arabic; a name we cannot map is left out rather than shown
  /// as Latin noise. The raw value stays in the data.
  static const Map<String, String> _sourceNames = <String, String>{
    'holyquran': 'القرآن الكريم',
    'quran': 'القرآن الكريم',
    'quran radio': 'إذاعة القرآن الكريم',
    'al quran': 'القرآن الكريم',
    'zad al quran': 'زاد القرآن',
  };

  String _sourceLabel(String uploader) {
    final String value = uploader.trim();
    if (value.isEmpty) {
      return '';
    }
    // Names arrive as "قرآن كريم - holyquran": keep the Arabic part and drop
    // the Latin half, so an Arabic screen stays Arabic.
    final List<String> arabicParts = value
        .split(RegExp(r'[-|•·–—]'))
        .map((String part) => part.trim())
        .where((String part) =>
            part.isNotEmpty && TextScript.hasArabic(part))
        .toList(growable: false);
    if (arabicParts.isNotEmpty) {
      return arabicParts.join(' ');
    }
    final String? mapped = _sourceNames[value.toLowerCase()];
    if (mapped != null) {
      return mapped;
    }
    // Latin-only name we have no Arabic for: keep the row clean.
    return '';
  }

}
