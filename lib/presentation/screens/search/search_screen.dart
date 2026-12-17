import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../domain/entities/library_entities.dart';
import '../../../domain/entities/media_item.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/media_tile.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.onOpenPlayer, required this.onOpenSettings});

  final VoidCallback onOpenPlayer;
  final VoidCallback onOpenSettings;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  List<MediaItem> _results = <MediaItem>[];
  bool _searching = false;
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
    final LibraryProvider library = context.read<LibraryProvider>();
    final SettingsProvider settings = context.read<SettingsProvider>();
    setState(() {
      _searching = true;
      _searched = true;
    });
    await library.search(term);
    await library.addSearchTerm(term, privateMode: settings.settings.privateMode);
    if (!mounted) {
      return;
    }
    setState(() {
      _results = library.items;
      _searching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final LibraryProvider library = context.watch<LibraryProvider>();
    final SettingsProvider settings = context.watch<SettingsProvider>();
    final ThemeData theme = Theme.of(context);
    final bool youtubeReady = settings.settings.hasYoutubeApiKey;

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
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _controller.clear();
                        setState(() {
                          _results = <MediaItem>[];
                          _searched = false;
                        });
                      },
                    ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: <Widget>[
              Icon(Icons.storage_outlined, size: 14, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: Text(l10n.t('search.localOnly'), style: theme.textTheme.bodySmall),
              ),
              if (!youtubeReady)
                TextButton(
                  onPressed: widget.onOpenSettings,
                  child: Text(l10n.t('search.configure')),
                ),
            ],
          ),
        ),
        if (!youtubeReady)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(l10n.t('search.youtubeKeyMissing'), style: theme.textTheme.bodyMedium),
                    const SizedBox(height: 4),
                    Text(l10n.t('search.youtubeKeyBody'), style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ),
          ),
        if (_searching) const LinearProgressIndicator(minHeight: 2),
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
          child: _searched && _results.isEmpty
              ? EmptyState(
                  icon: Icons.search_off,
                  title: l10n.t('search.noResults'),
                  body: l10n.t('search.noResultsBody'),
                )
              : ListView.builder(
                  itemCount: _results.length,
                  itemBuilder: (BuildContext context, int index) {
                    final MediaItem item = _results[index];
                    return MediaTile(
                      item: item,
                      showThumbnail: settings.settings.thumbnailsAllowed,
                      isFavorite: library.isFavorite(item.id),
                      onFavorite: () => library.toggleFavorite(item),
                      onTap: () async {
                        await context.read<PlayerProvider>().playItem(item, queue: _results, index: index);
                        widget.onOpenPlayer();
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}
