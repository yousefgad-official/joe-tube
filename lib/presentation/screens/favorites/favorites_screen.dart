import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../domain/entities/media_item.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/media_tile.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key, required this.onOpenPlayer});

  final VoidCallback onOpenPlayer;

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await context.read<LibraryProvider>().refreshFavorites();
      if (mounted) {
        setState(() => _loading = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final LibraryProvider library = context.watch<LibraryProvider>();
    final SettingsProvider settings = context.watch<SettingsProvider>();
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return library.favorites.isEmpty
        ? EmptyState(icon: Icons.favorite_border, title: l10n.t('favorites.empty'), body: l10n.t('favorites.emptyBody'))
        : ListView.builder(
            itemCount: library.favorites.length,
            itemBuilder: (BuildContext context, int index) {
              final MediaItem item = library.favorites[index];
              return MediaTile(
                item: item,
                showThumbnail: settings.settings.thumbnailsAllowed,
                isFavorite: true,
                onFavorite: () async {
                  await library.toggleFavorite(item);
                  await library.refreshFavorites();
                },
                onTap: () async {
                  await context.read<PlayerProvider>().playItem(item, queue: library.favorites, index: index);
                  widget.onOpenPlayer();
                },
              );
            },
          );
  }
}
