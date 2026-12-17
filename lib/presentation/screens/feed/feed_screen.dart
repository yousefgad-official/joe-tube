import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../data/ytdlp/ytdlp_service.dart';
import '../../providers/feed_provider.dart';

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
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: () => _submit(_controller.text),
                ),
              ),
            ),
          ),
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
              padding: const EdgeInsets.all(16),
              child: Text(
                'مش قادر أجيب النتائج.\n${feed.error}',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
              ),
            ),
          Expanded(
            child: feed.items.isEmpty && !feed.loading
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
                        leading: video.thumbnail.isEmpty
                            ? const SizedBox(width: 96, height: 54)
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Image.network(
                                  video.thumbnail,
                                  width: 96,
                                  height: 54,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const SizedBox(width: 96, height: 54),
                                ),
                              ),
                        title: Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          <String>[
                            if (_sourceLabel(video.uploader).isNotEmpty) _sourceLabel(video.uploader),
                            if (video.durationSeconds > 0) _duration(video.duration),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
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
            part.isNotEmpty && RegExp(r'[\u0600-\u06FF]').hasMatch(part))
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

  String _duration(Duration d) {
    final int minutes = d.inMinutes.remainder(60);
    final int seconds = d.inSeconds.remainder(60).abs();
    final String tail = seconds.toString().padLeft(2, '0');
    if (d.inHours > 0) {
      return '${d.inHours}:${minutes.toString().padLeft(2, '0')}:$tail';
    }
    return '$minutes:$tail';
  }
}
