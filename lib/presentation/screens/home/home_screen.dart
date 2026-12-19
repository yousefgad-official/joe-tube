import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/utils/empty_states.dart';
import '../../providers/feed_provider.dart';
import '../../providers/library_provider.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/section_header.dart';
import '../../widgets/category_strip.dart';
import '../../widgets/media_thumbnail.dart';
import '../../widgets/quick_download_button.dart';
import '../../widgets/site_grid.dart';
import '../browser/in_app_browser_screen.dart';
import '../../widgets/storage_permission_gate.dart';
import '../../../core/utils/error_text.dart';
import '../../../data/ytdlp/ytdlp_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenDownloads,
    required this.onOpenLibrary,
    required this.onOpenPlayer,
    this.onOpenVideo,
    this.onDownloadVideo,
  });

  final VoidCallback onOpenDownloads;
  final VoidCallback onOpenLibrary;
  final VoidCallback onOpenPlayer;

  /// Opens a shelf item. The shell owns how a video is played.
  final ValueChanged<YtdlpVideo>? onOpenVideo;

  /// The download icon on a row: the quality sheet.
  final ValueChanged<YtdlpVideo>? onDownloadVideo;


  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _search = TextEditingController();
  bool _searched = false;
  bool _openedOnce = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String raw) async {
    final String query = raw.trim();
    if (query.isEmpty) {
      return;
    }
    setState(() => _searched = true);
    final FeedProvider feed = context.read<FeedProvider>();
    // The strip under the field decides which surface draws, and it sits on
    // YouTube by default. Searching without switching to the search tab put the
    // rows in the model and left the shelf on screen: the field looked broken
    // even when twelve results had arrived.
    if (feed.homeCategory != 0) {
      await feed.loadHomeCategory(0);
    }
    await feed.search(query);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final LibraryProvider library = context.read<LibraryProvider>();
      await library.refresh();
      await library.refreshHistory();
      await library.refreshFavorites();
      // The shelf used to open empty and stay empty: loadHome existed but no
      // one called it, so it only filled after a tap on a tab or a pull to
      // refresh. A phone left on the home feed said "nothing yet" while the
      // search behind it worked.
      if (!mounted || _openedOnce) {
        return;
      }
      _openedOnce = true;
      final FeedProvider feed = context.read<FeedProvider>();
      if (FeedProvider.homeCategoryQueries[feed.homeCategory].isNotEmpty) {
        unawaited(feed.loadHome());
      }
    });
  }

  Future<void> _importFiles() async {
    final LibraryProvider library = context.read<LibraryProvider>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final AppLocalizations l10n = AppLocalizations.of(context);
    // The system picker hands over the file the user chose, so a refused media
    // permission explains itself but must not stop the import: asking is help,
    // not a gate.
    await ensureStoragePermission(context);
    final List<PlatformFile> picked = await FilePicker.pickFiles(type: FileType.media);
    if (picked.isEmpty) {
      return;
    }
    final List<String> paths = picked
        .map((PlatformFile file) => file.path)
        .whereType<String>()
        .toList(growable: false);
    final int count = await library.importFiles(paths);
    if (!mounted) {
      return;
    }
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.n('library.imported', <String, Object>{'count': count}))),
    );
  }

  void _openBrowser(String url) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => InAppBrowserScreen(initialUrl: url)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final LibraryProvider library = context.watch<LibraryProvider>();
    final FeedProvider feed = context.watch<FeedProvider>();
    final SettingsProvider settings = context.watch<SettingsProvider>();
    final bool allowThumbnails = settings.settings.thumbnailsAllowed;
    final ThemeData theme = Theme.of(context);

    final int tab = feed.homeCategory;

    return RefreshIndicator(
      onRefresh: () async {
        await library.refresh();
        await library.refreshHistory();
        if (FeedProvider.homeCategoryQueries[tab].isNotEmpty) {
          await feed.loadHomeCategory(tab);
        }
      },
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          // The Download surface: one search field, then the tab strip, then the
          // tab's own content. Nothing here opens a browser first.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: _runSearch,
              decoration: InputDecoration(
                hintText: l10n.t('home.searchHint'),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: l10n.t('common.clear'),
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _search.clear();
                          setState(() => _searched = false);
                        },
                      ),
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
            ),
          ),
          CategoryStrip(
            // The strip the reference app keeps under the search field, in its
            // order: Search, YouTube, Music, More, Sub.
            labels: <String>[
              l10n.t('home.tabSearch'),
              l10n.t('home.tabYoutube'),
              l10n.t('home.tabMusic'),
              l10n.t('home.tabMore'),
            ],
            selected: tab,
            onSelected: (int index) => unawaited(feed.loadHomeCategory(index)),
          ),
          if (tab == 0) ..._searchSurface(l10n, feed, theme)
          else if (tab == 1 || tab == 2) ..._feedSurface(l10n, feed, theme, allowThumbnails, audio: tab == 2)
          else ..._moreSurface(l10n, theme),
        ],
      ),
    );
  }

  /// Search: the field's results, with the same rows the feed uses.
  List<Widget> _searchSurface(AppLocalizations l10n, FeedProvider feed, ThemeData theme) {
    if (!_searched) {
      return <Widget>[
        SectionHeader(title: l10n.t('home.tabSearch')),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Text(l10n.t('home.searchPrompt'), style: theme.textTheme.bodySmall),
        ),
      ];
    }
    if (feed.searchLoading && feed.searchItems.isEmpty) {
      return const <Widget>[Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))];
    }
    if (feed.searchError != null && feed.searchItems.isEmpty) {
      return <Widget>[
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(feed.searchError!, style: theme.textTheme.bodyMedium),
        ),
      ];
    }
    if (feed.searchItems.isEmpty) {
      return <Widget>[
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            l10n.t(emptyFeedMessageKey(filteredOut: feed.hiddenByFilter > 0, searching: true)),
            style: theme.textTheme.bodyMedium,
          ),
        ),
      ];
    }
    return <Widget>[
      for (final YtdlpVideo video in feed.searchItems) _videoRow(video),
    ];
  }

  /// YouTube and Music: the feed for that tab, as full-width rows with the
  /// download arrow on the row itself.
  List<Widget> _feedSurface(
    AppLocalizations l10n,
    FeedProvider feed,
    ThemeData theme,
    bool allowThumbnails, {
    required bool audio,
  }) {
    if (feed.loading && feed.items.isEmpty) {
      // The first search can take half a minute while the engine starts. A bare
      // spinner says nothing; this says what is happening.
      return <Widget>[
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: <Widget>[
              const CircularProgressIndicator(),
              const SizedBox(height: 12),
              Text(l10n.t('home.preparing'), style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ];
    }
    if (feed.error != null && feed.items.isEmpty) {
      return <Widget>[
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(ErrorText.friendly(feed.error!), style: theme.textTheme.bodyMedium),
        ),
      ];
    }
    if (feed.items.isEmpty) {
      return <Widget>[
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            l10n.t(emptyFeedMessageKey(filteredOut: feed.hiddenByFilter > 0, searching: false)),
            style: theme.textTheme.bodyMedium,
          ),
        ),
      ];
    }
    return <Widget>[
      for (final YtdlpVideo video in feed.items.take(30))
        _videoRow(video, allowThumbnails: allowThumbnails, audio: audio),
    ];
  }

  /// More: the site shortcuts, then the ways to bring something in.
  List<Widget> _moreSurface(AppLocalizations l10n, ThemeData theme) {
    final LibraryProvider library = context.watch<LibraryProvider>();
    return <Widget>[
      SiteGrid(onOpen: (SiteShortcut site) => _openBrowser(site.url)),
      SectionHeader(title: l10n.t('home.quickActions')),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: <Widget>[
            FilledButton.icon(
              onPressed: widget.onOpenDownloads,
              icon: const Icon(Icons.link, size: 18),
              label: Text(l10n.t('home.addLink')),
            ),
            OutlinedButton.icon(
              onPressed: _importFiles,
              icon: const Icon(Icons.folder_open, size: 18),
              label: Text(l10n.t('home.importFiles')),
            ),
            OutlinedButton.icon(
              onPressed: widget.onOpenLibrary,
              icon: const Icon(Icons.video_library_outlined, size: 18),
              label: Text(l10n.t('nav.library')),
            ),
          ],
        ),
      ),
      SectionHeader(title: l10n.t('home.recentlyAdded')),
      if (library.items.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: EmptyState(
            icon: Icons.play_circle_outline,
            title: l10n.t('home.emptyTitle'),
            body: l10n.t('home.emptyBody'),
            action: FilledButton.icon(
              onPressed: widget.onOpenDownloads,
              icon: const Icon(Icons.link),
              label: Text(l10n.t('home.addLink')),
            ),
          ),
        ),
    ];
  }

  /// One feed row: 16:9 thumbnail, two-line title, uploader, and the download
  /// arrow the reference puts on every row.
  Widget _videoRow(YtdlpVideo video, {bool allowThumbnails = true, bool audio = false}) {
    // The whole row opens the video, not just the picture. Only the 136-pixel
    // thumbnail used to carry a handler, while the row's accessibility node
    // advertised the full width as clickable: a tap on the title - where a
    // person actually aims - landed on nothing, and TalkBack users were told a
    // row was a button when it was not. A device run tapped the middle of a row
    // and the screen never changed, which is exactly this.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.onOpenVideo?.call(video),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: NetworkThumbnail(
                url: allowThumbnails ? video.thumbnail : '',
                width: 136,
                height: 76,
                placeholder: const ColoredBox(color: Color(0xFF1A1A1A)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    video.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    video.uploader,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            QuickDownloadButton(url: video.webpageUrl, title: video.title, audioOnly: audio),
          ],
        ),
      ),
    );
  }
}
