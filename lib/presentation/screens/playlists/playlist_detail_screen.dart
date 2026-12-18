import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../domain/entities/media_item.dart';
import '../../../domain/entities/playlist.dart';
import '../../providers/player_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/media_tile.dart';

class PlaylistDetailScreen extends StatefulWidget {
  const PlaylistDetailScreen({super.key, required this.playlist, required this.onOpenPlayer});

  final Playlist playlist;
  final VoidCallback onOpenPlayer;

  @override
  State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<PlaylistDetailScreen> {
  List<MediaItem> _items = <MediaItem>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final PlaylistProvider provider = context.read<PlaylistProvider>();
    final List<MediaItem> items = widget.playlist.isSmart
        ? await provider.evaluateSmart(widget.playlist.smartQuery)
        : await provider.loadItems(widget.playlist.id);
    if (!mounted) {
      return;
    }
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.playlist.name),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.t('playlists.duplicates'),
            icon: const Icon(Icons.content_copy_outlined),
            onPressed: () async {
              final PlaylistProvider provider = context.read<PlaylistProvider>();
              final List<MediaItem> duplicates =
                  await provider.duplicates(widget.playlist.id);
              final int removed = await provider.removeDuplicates(widget.playlist.id);
              if (!context.mounted) {
                return;
              }
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    duplicates.isEmpty
                        ? l10n.t('common.none')
                        : l10n.n('playlists.removeDuplicates', <String, Object>{'count': removed}),
                  ),
                ),
              );
              await _load();
            },
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? EmptyState(icon: Icons.queue_music, title: l10n.t('playlists.emptyPlaylist'))
              : ListView.builder(
                  itemCount: _items.length,
                  itemBuilder: (BuildContext context, int index) {
                    final MediaItem item = _items[index];
                    return MediaTile(
                      item: item,
                      showThumbnail: false,
                      trailing: widget.playlist.isSmart
                          ? null
                          : IconButton(
                              tooltip: l10n.t('playlists.removeFrom'),
                              icon: const Icon(Icons.remove_circle_outline, size: 20),
                              onPressed: () async {
                                await context
                                    .read<PlaylistProvider>()
                                    .removeItem(widget.playlist.id, item.id);
                                await _load();
                              },
                            ),
                      onTap: () async {
                        await context.read<PlayerProvider>().playItem(item, queue: _items, index: index);
                        widget.onOpenPlayer();
                      },
                    );
                  },
                ),
    );
  }
}
