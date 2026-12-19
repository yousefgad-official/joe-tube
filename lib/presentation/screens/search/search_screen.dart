import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../data/ytdlp/ytdlp_service.dart';
import '../../../domain/entities/download_task.dart';
import '../../../domain/entities/quick_download_result.dart';
import '../../../domain/entities/library_entities.dart';
import '../../providers/feed_provider.dart';
import '../../providers/download_provider.dart';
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
  const SearchScreen({
    super.key,
    required this.onOpenVideo,
    required this.onOpenSettings,
    this.onDownloadVideo,
  });

  final void Function(YtdlpVideo video) onOpenVideo;

  /// The download icon on a row: the quality sheet.
  final void Function(YtdlpVideo video)? onDownloadVideo;
  final VoidCallback onOpenSettings;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();

  /// The batch queue: one run at a time, and a stop that the loop honours.
  int _batchRun = 0;
  bool _batchStopped = false;
  String? _batchCurrentUrl;
  bool _searched = false;

  /// Batch download: long-press a row to start selecting, then one yellow pill
  /// downloads everything selected at the default quality.
  bool _selecting = false;
  final Set<String> _selected = <String>{};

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
            onChanged: (_) => setState(() {}),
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
                      : l10n.t('search.moreResultsFailed'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: feed.searchItems.isEmpty ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (feed.searchErrorDetail.isNotEmpty)
                  TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (BuildContext ctx) => AlertDialog(
                        title: Text(l10n.t('common.details')),
                        content: SingleChildScrollView(child: SelectableText(feed.searchErrorDetail)),
                        actions: <Widget>[
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            child: Text(l10n.t('common.close')),
                          ),
                        ],
                      ),
                    ),
                    child: Text(l10n.t('common.details')),
                  ),
              ],
            ),
          ),
        // Nothing typed and nothing remembered used to leave a black screen
        // with a search box on it, which reads as a broken app. Say what the
        // field is for instead.
        if (!_searched && library.recentSearches.isEmpty && !feed.searchLoading && feed.searchError == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.search, size: 20, color: theme.colorScheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.t('search.promptTitle'),
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.t('search.promptBody'),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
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
              : Stack(
                  children: <Widget>[
                    ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 72),
                  itemCount: feed.searchItems.length,
                  itemBuilder: (BuildContext context, int index) {
                    final YtdlpVideo video = feed.searchItems[index];
                    final String uploader = TextScript.hasArabic(video.uploader) ? video.uploader.trim() : '';
                    final String meta = <String>[
                      if (uploader.isNotEmpty) uploader,
                      if (video.durationSeconds > 0) Formatters.duration(Duration(seconds: video.durationSeconds.round())),
                    ].join(' · ');
                    final bool picked = _selected.contains(video.id);
                    return ListTile(
                      onLongPress: () => setState(() {
                        _selecting = true;
                        _selected.add(video.id);
                      }),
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
                      trailing: _selecting
                          ? Icon(picked ? Icons.check_circle : Icons.radio_button_unchecked)
                          : QuickDownloadButton(
                              url: video.webpageUrl,
                              title: video.title,
                              onShowFormats: widget.onDownloadVideo == null
                                  ? null
                                  : () => widget.onDownloadVideo!(video),
                            ),
                      onTap: () {
                        if (_selecting) {
                          setState(() {
                            if (picked) {
                              _selected.remove(video.id);
                            } else {
                              _selected.add(video.id);
                            }
                            if (_selected.isEmpty) {
                              _selecting = false;
                            }
                          });
                          return;
                        }
                        widget.onOpenVideo(video);
                      },
                    );
                  },
                    ),
                    if (_selecting)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 16,
                        child: Center(
                          child: Material(
                            color: Theme.of(context).colorScheme.primary,
                            borderRadius: BorderRadius.circular(22),
                            elevation: 3,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(22),
                              onTap: () => _downloadSelected(feed.searchItems),
                              child: SizedBox(
                                // The reference sheet measures the batch pill at 48dp.
                                height: 48,
                                child: Padding(
                                  padding: const EdgeInsetsDirectional.only(start: 20, end: 4),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Text(
                                        l10n.n('search.downloadSelected', <String, Object>{'count': _selected.length}),
                                        style: TextStyle(
                                          color: Theme.of(context).colorScheme.onPrimary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Icon(Icons.download, color: Theme.of(context).colorScheme.onPrimary),
                                      SizedBox(
                                        width: 40,
                                        height: 40,
                                        child: IconButton(
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                                          tooltip: l10n.t('common.cancel'),
                                          icon: Icon(Icons.close,
                                              color: Theme.of(context).colorScheme.onPrimary, size: 18),
                                          onPressed: () => setState(() {
                                            _selecting = false;
                                            _selected.clear();
                                          }),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  /// One quality for the whole selection: the saved default, which is what the
  /// single-row button uses too, so a batch and a single download agree.
  Future<void> _downloadSelected(List<YtdlpVideo> videos) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final DownloadProvider downloads = context.read<DownloadProvider>();
    final List<YtdlpVideo> chosen =
        videos.where((YtdlpVideo video) => _selected.contains(video.id)).toList(growable: false);
    setState(() {
      _selecting = false;
      _selected.clear();
    });
    int started = 0;
    // The batch runs one link at a time on purpose: five extracts at once is how
    // a source decides you are a bot. What it was missing is a stop.
    _batchStopped = false;
    final int run = ++_batchRun;
    // A batch of five used to run five full extracts with nothing on screen.
    // Now it says where it is, and it can be stopped.
    final ScaffoldFeatureController<SnackBar, SnackBarClosedReason> progress =
        messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.n('search.downloadingProgress',
            <String, Object>{'done': 0, 'total': chosen.length})),
        duration: const Duration(minutes: 10),
        action: SnackBarAction(
          label: l10n.t('search.stopQueue'),
          onPressed: () => _stopBatch(downloads, current: _batchCurrentUrl),
        ),
      ),
    );
    for (int i = 0; i < chosen.length; i++) {
      final YtdlpVideo video = chosen[i];
      if (!mounted || _batchStopped || run != _batchRun) {
        break;
      }
      progress.close();
      _batchCurrentUrl = video.webpageUrl;
      messenger.showSnackBar(SnackBar(
        content: Text(l10n.n('search.downloadingProgress',
            <String, Object>{'done': i, 'total': chosen.length})),
        duration: const Duration(seconds: 1),
        action: SnackBarAction(
          label: l10n.t('search.stopQueue'),
          onPressed: () => _stopBatch(downloads, current: _batchCurrentUrl),
        ),
      ));
      final QuickDownloadResult result =
          await downloads.quickDownload(url: video.webpageUrl, title: video.title);
      if (result == QuickDownloadResult.cancelled) {
        // The stop arrived while this link was being read: nothing was queued
        // for it, so the queue is genuinely stopped here.
        break;
      }
      if (result == QuickDownloadResult.alreadyDownloaded) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.t('downloads.alreadyHave'))));
        continue;
      }
      if (result == QuickDownloadResult.started) {
        started++;
      }
      if (_batchStopped) {
        // The stop arrived while this file was starting: it must not keep
        // running in the background after the user said stop.
        final DownloadTask? task = downloads.taskForUrl(video.webpageUrl);
        if (task != null) {
          await downloads.cancel(task.id);
        }
        break;
      }
    }
    _batchCurrentUrl = null;
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.n(_batchStopped ? 'search.downloadedStopped' : 'search.downloadedCount',
            <String, Object>{'count': started})),
      ),
    );
  }

  /// Stops the queue where it is: what finished stays, what has not started
  /// never starts, and a link being read is not queued at all.
  void _stopBatch(DownloadProvider downloads, {String? current}) {
    _batchStopped = true;
    _batchRun++;
    if (current != null) {
      downloads.cancelPreparing(current);
      final DownloadTask? task = downloads.taskForUrl(current);
      if (task != null) {
        downloads.cancel(task.id);
      }
    }
    if (mounted) {
      setState(() {});
    }
  }
}
