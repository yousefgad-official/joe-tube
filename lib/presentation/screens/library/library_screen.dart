import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../domain/entities/media_item.dart';
import '../../../domain/repositories/media_repository.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/vault_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/media_grid_card.dart';
import '../../widgets/media_tile.dart';
import '../../widgets/quick_download_button.dart';
import '../../widgets/storage_permission_gate.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key, required this.onOpenPlayer, required this.onOpenDownloads});

  final VoidCallback onOpenPlayer;
  final VoidCallback onOpenDownloads;

  Future<void> _import(BuildContext context) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final LibraryProvider library = context.read<LibraryProvider>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    // Reading the user's own videos and songs needs the media permission; ask
    // for it here, at the moment the screen needs it, not at start-up.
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
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.n('library.imported', <String, Object>{'count': count}))),
    );
  }

  /// Files can outlive the app's database: a reinstall clears the data and
  /// leaves the downloads. This finds them again instead of asking the user to
  /// download a gigabyte a second time.
  Future<void> _rescan(BuildContext context) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final LibraryProvider library = context.read<LibraryProvider>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await ensureStoragePermission(context);
    final int added = await library.rescan();
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.n('library.rescanned', <String, Object>{'count': added}))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final LibraryProvider library = context.watch<LibraryProvider>();
    final SettingsProvider settings = context.watch<SettingsProvider>();
    final ThemeData theme = Theme.of(context);
    final String view = settings.settings.libraryViewMode;
    final bool allowThumbnails = settings.settings.thumbnailsAllowed;
    // A locked file is in the vault, so the playback list leaves it out; that is
    // the whole point of locking it.
    final VaultProvider vault = context.watch<VaultProvider>();
    final List<MediaItem> items = library.items
        .where((MediaItem item) => item.localPath == null || !vault.isLocked(item.localPath!))
        .toList(growable: false);

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(
            children: <Widget>[
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      ChoiceChip(
                        label: Text(l10n.t('library.all')),
                        selected: library.filterKind == null,
                        onSelected: (_) => library.setKindFilter(null),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text('${l10n.t('library.videos')} (${library.videoCount})'),
                        selected: library.filterKind == MediaKind.video,
                        onSelected: (_) => library.setKindFilter(MediaKind.video),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text('${l10n.t('library.audioOnly')} (${library.audioCount})'),
                        selected: library.filterKind == MediaKind.audio,
                        onSelected: (_) => library.setKindFilter(MediaKind.audio),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: l10n.t('library.rescan'),
                icon: library.scanning
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh),
                onPressed: library.scanning ? null : () => _rescan(context),
              ),
              PopupMenuButton<MediaSort>(
                tooltip: l10n.t('library.sortBy'),
                icon: const Icon(Icons.sort),
                onSelected: library.setSort,
                itemBuilder: (BuildContext context) => <PopupMenuEntry<MediaSort>>[
                  PopupMenuItem<MediaSort>(value: MediaSort.recent, child: Text(l10n.t('library.sortRecent'))),
                  PopupMenuItem<MediaSort>(value: MediaSort.title, child: Text(l10n.t('library.sortTitle'))),
                  PopupMenuItem<MediaSort>(value: MediaSort.duration, child: Text(l10n.t('library.sortDuration'))),
                ],
              ),
              PopupMenuButton<String>(
                tooltip: l10n.t('library.viewMode'),
                icon: Icon(
                  switch (view) {
                    'grid' => Icons.grid_view,
                    'compact' => Icons.view_headline,
                    'minimal' => Icons.format_align_left,
                    _ => Icons.view_list,
                  },
                ),
                onSelected: settings.setLibraryViewMode,
                itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                  PopupMenuItem<String>(value: 'list', child: Text(l10n.t('library.viewList'))),
                  PopupMenuItem<String>(value: 'grid', child: Text(l10n.t('library.viewGrid'))),
                  PopupMenuItem<String>(value: 'compact', child: Text(l10n.t('library.compact'))),
                  PopupMenuItem<String>(value: 'minimal', child: Text(l10n.t('library.minimal'))),
                ],
              ),
              IconButton(
                tooltip: l10n.t('library.hideThumbnails'),
                onPressed: () => settings.setHideThumbnails(!settings.settings.hideThumbnails),
                icon: Icon(
                  settings.settings.hideThumbnails ? Icons.image_not_supported : Icons.image_outlined,
                  color: settings.settings.hideThumbnails ? AppColors.orange : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              IconButton(
                tooltip: l10n.t('home.importFiles'),
                onPressed: () => _import(context),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
        if (library.loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: items.isEmpty
              ? EmptyState(
                  icon: Icons.video_library_outlined,
                  title: l10n.t('library.empty'),
                  body: l10n.t('library.emptyBody'),
                  action: Wrap(
                    spacing: 10,
                    children: <Widget>[
                      FilledButton.icon(
                        onPressed: () => _import(context),
                        icon: const Icon(Icons.folder_open, size: 18),
                        label: Text(l10n.t('home.importFiles')),
                      ),
                      OutlinedButton.icon(
                        onPressed: onOpenDownloads,
                        icon: const Icon(Icons.link, size: 18),
                        label: Text(l10n.t('home.addLink')),
                      ),
                    ],
                  ),
                )
              : view == 'grid'
                  ? GridView.builder(
                      padding: const EdgeInsets.all(12),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 220,
                        childAspectRatio: 0.78,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      itemCount: items.length,
                      itemBuilder: (BuildContext context, int index) {
                        final MediaItem item = items[index];
                        return MediaGridCard(
                          item: item,
                          width: 220,
                          showThumbnail: allowThumbnails,
                          onTap: () async {
                            await context.read<PlayerProvider>().playItem(
                                  item,
                                  queue: items,
                                  index: index,
                                );
                            onOpenPlayer();
                          },
                        );
                      },
                    )
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (BuildContext context, int index) {
                        final MediaItem item = items[index];
                        return Dismissible(
                          key: ValueKey<String>(item.id),
                          direction: DismissDirection.endToStart,
                          confirmDismiss: (DismissDirection direction) async {
                            return showDialog<bool>(
                                  context: context,
                                  builder: (BuildContext ctx) => AlertDialog(
                                    title: Text(l10n.t('library.deleteConfirm')),
                                    actions: <Widget>[
                                      TextButton(
                                        onPressed: () => Navigator.of(ctx).pop(false),
                                        child: Text(l10n.t('common.cancel')),
                                      ),
                                      FilledButton(
                                        onPressed: () => Navigator.of(ctx).pop(true),
                                        child: Text(l10n.t('common.delete')),
                                      ),
                                    ],
                                  ),
                                );
                          },
                          onDismissed: (_) async {
                            await library.deleteItem(item);
                          },
                          background: Container(
                            alignment: AlignmentDirectional.centerEnd,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            color: AppColors.danger,
                            child: const Icon(Icons.delete_outline, color: Colors.white),
                          ),
                          child: MediaTile(
                            item: item,
                            // A library row can be downloaded again from its own
                            // link; a local file with no link has nothing to fetch.
                            trailing: item.sourceId.startsWith('http')
                                ? QuickDownloadButton(url: item.sourceId, title: item.title)
                                : null,
                            compact: view == 'minimal' || view == 'compact',
                            showThumbnail: allowThumbnails && view == 'list',
                            isFavorite: library.isFavorite(item.id),
                            onFavorite: () => library.toggleFavorite(item),
                            onTap: () async {
                              await context.read<PlayerProvider>().playItem(
                                    item,
                                    queue: items,
                                    index: index,
                                  );
                              onOpenPlayer();
                            },
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
