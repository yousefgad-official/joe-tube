import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';
import '../../domain/entities/playlist.dart';

class PlaylistPickerSheet extends StatelessWidget {
  const PlaylistPickerSheet({
    super.key,
    required this.playlists,
    required this.onPicked,
    required this.onCreate,
  });

  final List<Playlist> playlists;
  final ValueChanged<Playlist> onPicked;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: <Widget>[
                Expanded(child: Text(l10n.t('playlists.addTo'), style: Theme.of(context).textTheme.titleMedium)),
                TextButton.icon(
                  onPressed: onCreate,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(l10n.t('playlists.new')),
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: <Widget>[
                for (final Playlist playlist in playlists)
                  ListTile(
                    leading: const Icon(Icons.queue_music),
                    title: Text(playlist.name),
                    subtitle: Text(l10n.n('playlists.items', <String, Object>{'count': playlist.itemCount})),
                    onTap: () => onPicked(playlist),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
