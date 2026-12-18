import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/entities/media_item.dart';
import '../../providers/feed_provider.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/brand_logo.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/media_tile.dart';
import '../../widgets/section_header.dart';
import '../../widgets/category_strip.dart';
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
  });

  final VoidCallback onOpenDownloads;
  final VoidCallback onOpenLibrary;
  final VoidCallback onOpenPlayer;

  /// Opens a shelf item. The shell owns how a video is played.
  final ValueChanged<YtdlpVideo>? onOpenVideo;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final LibraryProvider library = context.read<LibraryProvider>();
      await library.refresh();
      await library.refreshHistory();
      await library.refreshFavorites();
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

    return RefreshIndicator(
      onRefresh: () async {
        await library.refresh();
        await library.refreshHistory();
      },
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: <Widget>[
                const BrandLogo(height: 30),
                const Spacer(),
                IconButton(
                  tooltip: l10n.t('common.refresh'),
                  onPressed: () async {
                    await library.refresh();
                    await library.refreshHistory();
                  },
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(l10n.t('app.tagline'), style: theme.textTheme.bodySmall),
          ),
          // Browser first: one search field over the site shortcuts, the way the
          // app this layout comes from works, and the way the user asked for it.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              textInputAction: TextInputAction.go,
              onSubmitted: (String value) {
                final String query = value.trim();
                if (query.isEmpty) {
                  return;
                }
                final String target = query.startsWith('http')
                    ? query
                    : 'https://m.youtube.com/results?search_query=${Uri.encodeComponent(query)}';
                _openBrowser(target);
              },
              decoration: InputDecoration(
                hintText: l10n.t('home.searchHint'),
                prefixIcon: const Icon(Icons.search),
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
            ),
          ),
          if (feed.loading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          CategoryStrip(
            // The strip the reference app keeps under the search field. The
            // labels are its five shelves; the content behind them stays Quran.
            labels: <String>[
              l10n.t('home.tabSearch'),
              l10n.t('home.tabYoutube'),
              l10n.t('home.tabMusic'),
              l10n.t('home.tabMore'),
              l10n.t('home.tabSubs'),
            ],
            selected: feed.homeCategory,
            onSelected: (int index) =>
                unawaited(context.read<FeedProvider>().loadHomeCategory(index)),
          ),
          // The shelf the strip selects, drawn right under it. Without this the
          // strip cost a full yt-dlp search per tap and changed nothing.
          if (feed.items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: SizedBox(
                height: 176,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: feed.items.take(12).length,
                  itemBuilder: (BuildContext context, int index) {
                    final YtdlpVideo video = feed.items.take(12).elementAt(index);
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: SizedBox(
                        width: 200,
                        child: Card(
                          child: InkWell(
                            onTap: () => widget.onOpenVideo?.call(video),
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      video.title,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    video.uploader,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            )
          else if (feed.error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(ErrorText.friendly(feed.error!), style: theme.textTheme.bodySmall),
            ),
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
          if (library.loading) const LinearProgressIndicator(minHeight: 2),
          if (library.items.isEmpty && !library.loading)
            Padding(
              padding: const EdgeInsets.only(top: 40),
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
            )
          else ...<Widget>[
            if (library.historyItems.isNotEmpty) ...<Widget>[
              SectionHeader(title: l10n.t('home.continueWatching')),
              SizedBox(
                height: 168,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: library.historyItems.take(10).length,
                  itemBuilder: (BuildContext context, int index) {
                    final MediaItem item = library.historyItems.take(10).elementAt(index);
                    final double progress = library.historyFor(item.id)?.progress ?? 0;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: SizedBox(
                        width: 200,
                        child: Card(
                          child: InkWell(
                            onTap: () async {
                              await context.read<PlayerProvider>().playItem(item);
                              widget.onOpenPlayer();
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      item.title,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  LinearProgressIndicator(value: progress, minHeight: 3),
                                  const SizedBox(height: 6),
                                  Text(
                                    <String>[
                                      if (item.durationMs != null) Formatters.durationFromMs(item.durationMs),
                                      item.author ?? '',
                                    ].where((String s) => s.isNotEmpty).join(' - '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
            SectionHeader(title: l10n.t('home.recentlyAdded')),
            for (final MediaItem item in library.items.take(12))
              MediaTile(
                item: item,
                showThumbnail: allowThumbnails,
                isFavorite: library.isFavorite(item.id),
                onFavorite: () => library.toggleFavorite(item),
                onTap: () async {
                  await context.read<PlayerProvider>().playItem(
                        item,
                        queue: library.items,
                      );
                  widget.onOpenPlayer();
                },
              ),
          ],
        ],
      ),
    );
  }
}
