import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
  static const List<String> _suggestions = <String>[
    'trending music videos',
    'Arabic songs 2026',
    'documentary',
    'football highlights',
    'tech reviews',
  ];

  final TextEditingController _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final FeedProvider feed = context.read<FeedProvider>();
      if (feed.items.isEmpty && !feed.loading) {
        feed.search(_suggestions.first);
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
        title: const Text('Open a link'),
        content: TextField(
          controller: linkController,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'https://…'),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(linkController.text.trim()),
            child: const Text('Open'),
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
                hintText: 'Search videos',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(28)),
                suffixIcon: IconButton(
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
                label: const Text('Open a link'),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _suggestions.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (BuildContext context, int index) {
                final String label = _suggestions[index];
                return ActionChip(
                  label: Text(label),
                  onPressed: () => _submit(label),
                );
              },
            ),
          ),
          if (feed.loading) const LinearProgressIndicator(),
          if (feed.error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Could not load results.\n${feed.error}',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
              ),
            ),
          Expanded(
            child: feed.items.isEmpty && !feed.loading
                ? Center(
                    child: Text(
                      'Search for something to watch.',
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
                            if (video.uploader.isNotEmpty) video.uploader,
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
