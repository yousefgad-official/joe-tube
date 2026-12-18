import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../data/ytdlp/ytdlp_service.dart';
import '../../../domain/entities/library_entities.dart';
import '../../providers/feed_provider.dart';
import '../../providers/library_provider.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/failure_state.dart';
import '../../widgets/media_thumbnail.dart';
import '../../widgets/quick_download_button.dart';
import '../../widgets/empty_state.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/text_script.dart';

/// Searches YouTube through yt-dlp and shows the rows as they arrive: the first
/// few land while the rest are still coming, so the screen is never blank for
/// the length of a full search. Rows are de-duplicated by video id inside
/// [FeedProvider] and filtered fail-closed by the content filter.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.onOpenVideo, required this.onOpenSettings});

  final void Function(YtdlpVideo video) onOpenVideo;
  final VoidCallback onOpenSettings;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  bool _searched = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<LibraryProvider>().refreshRecentSearches();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run(String term) async {
    final String trimmed = term.trim();
    if (trimmed.isEmpty) {
      return;
    }
    setState(() => _searched = true);
    final LibraryProvider library = context.read<LibraryProvider>();
    final SettingsProvider settings = context.read<SettingsProvider>();
    await library.addSearchTerm(trimmed, privateMode: settings.settings.privateMode);
    if (!mounted) {
      return;
    }
    // Not awaited on purpose: the provider notifies after the first rows land
    // and again when the rest arrive.
    context.read<FeedProvider>().searchRemote(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final LibraryProvider library = context.watch<LibraryProvider>();
    final FeedProvider feed = context.watch<FeedProvider>();
    final SettingsProvider settings = context.watch<SettingsProvider>();
    final ThemeData theme = Theme.of(context);
    final bool allowThumbnails = settings.settings.thumbnailsAllowed;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _controller,
            autofocus: false,
            textInputAction: TextInputAction.search,
            onSubmitted: _run,
            decoration: InputDecoration(
              hintText: l10n.t('search.hint'),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _controller.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: l10n.t('a11y.clearSearch'),
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _controller.clear();
                        setState(() => _searched = false);
                      },
                    ),
            ),
          ),
        ),
        if (feed.searchLoading) const LinearProgressIndicator(minHeight: 2),
        if (feed.searchError != null && _searched)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  feed.searchItems.isEmpty
                      ? feed.searchError!
                      : 'في نتايج أكتر مش عارف أجيبها دلوقتي.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: feed.searchItems.isEmpty ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (feed.searchErrorDetail.isNotEmpty)
                  TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (BuildContext ctx) => AlertDialog(
                        title: const Text('تفاصيل'),
                        content: SingleChildScrollView(child: SelectableText(feed.searchErrorDetail)),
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
        if (!_searched && library.recentSearches.isNotEmpty) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            child: Row(
              children: <Widget>[
                Expanded(child: Text(l10n.t('search.recent'), style: theme.textTheme.titleSmall)),
                TextButton(
                  onPressed: () => library.clearSearchHistory(),
                  child: Text(l10n.t('search.clearHistory')),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: <Widget>[
              for (final SearchHistoryEntry entry in library.recentSearches)
                ActionChip(
                  label: Text(entry.query),
                  onPressed: () {
                    _controller.text = entry.query;
                    _run(entry.query);
                  },
                ),
            ],
          ),
        ],
        Expanded(
          child: feed.searchError != null && feed.searchItems.isEmpty && !feed.searchLoading
              // A failure is never an empty list: say what happened and offer
              // a retry, with the raw text behind the details control.
              ? FailureState(
                  message: feed.searchError!,
                  details: feed.searchErrorDetail,
                  onRetry: () => _run(_controller.text.trim()),
                )
              : _searched && feed.searchItems.isEmpty && !feed.searchLoading
              ? EmptyState(
                  icon: Icons.search_off,
                  title: l10n.t('search.noResults'),
                  body: l10n.t('search.noResultsBody'),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: feed.searchItems.length,
                  itemBuilder: (BuildContext context, int index) {
                    final YtdlpVideo video = feed.searchItems[index];
                    final String uploader = TextScript.hasArabic(video.uploader) ? video.uploader.trim() : '';
                    final String meta = <String>[
                      if (uploader.isNotEmpty) uploader,
                      if (video.durationSeconds > 0) Formatters.duration(Duration(seconds: video.durationSeconds.round())),
                    ].join(' · ');
                    return ListTile(
                      leading: NetworkThumbnail(
                        url: allowThumbnails ? video.thumbnail : '',
                        width: 96,
                        height: 54,
                        radius: 6,
                        placeholder: const SizedBox(width: 96, height: 54),
                      ),
                      title: Text(video.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: meta.isEmpty
                          ? null
                          : Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: QuickDownloadButton(url: video.webpageUrl, title: video.title),
                      onTap: () => widget.onOpenVideo(video),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
