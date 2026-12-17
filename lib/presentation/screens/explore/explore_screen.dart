import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../domain/entities/media_item.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/media_grid_card.dart';
import '../../widgets/section_header.dart';

class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key, required this.onOpenDownloads, required this.onOpenPlayer});

  final VoidCallback onOpenDownloads;
  final VoidCallback onOpenPlayer;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final LibraryProvider library = context.watch<LibraryProvider>();
    final SettingsProvider settings = context.watch<SettingsProvider>();
    final ThemeData theme = Theme.of(context);
    final bool allowThumbnails = settings.settings.thumbnailsAllowed;
    final List<MediaItem> videos =
        library.items.where((MediaItem i) => i.kind == MediaKind.video).toList(growable: false);
    final List<MediaItem> audio =
        library.items.where((MediaItem i) => i.kind == MediaKind.audio).toList(growable: false);

    return ListView(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(l10n.t('explore.subtitle'), style: theme.textTheme.bodySmall),
        ),
        SectionHeader(title: l10n.t('explore.local')),
        if (videos.isEmpty && audio.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l10n.t('library.emptyBody'), style: theme.textTheme.bodySmall),
          )
        else
          SizedBox(
            height: 200,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: <Widget>[
                for (final MediaItem item in <MediaItem>[...videos, ...audio].take(12))
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: MediaGridCard(
                      item: item,
                      showThumbnail: allowThumbnails,
                      onTap: () async {
                        await context.read<PlayerProvider>().playItem(item, queue: library.items);
                        onOpenPlayer();
                      },
                    ),
                  ),
              ],
            ),
          ),
        SectionHeader(title: l10n.t('explore.categories')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              ActionChip(
                avatar: const Icon(Icons.movie_outlined, size: 16),
                label: Text('${l10n.t('explore.video')} (${videos.length})'),
                onPressed: () => library.setKindFilter(MediaKind.video),
              ),
              ActionChip(
                avatar: const Icon(Icons.graphic_eq, size: 16),
                label: Text('${l10n.t('explore.audio')} (${audio.length})'),
                onPressed: () => library.setKindFilter(MediaKind.audio),
              ),
              ActionChip(
                avatar: const Icon(Icons.link, size: 16),
                label: Text(l10n.t('home.addLink')),
                onPressed: onOpenDownloads,
              ),
            ],
          ),
        ),
        SectionHeader(title: l10n.t('explore.youtube')),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.play_circle_outline, color: theme.colorScheme.primary),
                    const SizedBox(width: 8),
                    Expanded(child: Text(l10n.t('player.officialPlayer'), style: theme.textTheme.bodyMedium)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(l10n.t('player.downloadUnavailableBody'), style: theme.textTheme.bodySmall),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: onOpenDownloads,
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: Text(l10n.t('explore.openInYoutube')),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}
