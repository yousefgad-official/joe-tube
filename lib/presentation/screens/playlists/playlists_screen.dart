import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../domain/entities/playlist.dart';
import '../../providers/playlist_provider.dart';
import '../../widgets/empty_state.dart';
import 'playlist_detail_screen.dart';

class PlaylistsScreen extends StatefulWidget {
  const PlaylistsScreen({super.key, required this.onOpenPlayer});

  final VoidCallback onOpenPlayer;

  @override
  State<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends State<PlaylistsScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await context.read<PlaylistProvider>().refresh();
      if (mounted) {
        setState(() => _loading = false);
      }
    });
  }

  Future<void> _create(BuildContext context) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final PlaylistProvider provider = context.read<PlaylistProvider>();
    final TextEditingController name = TextEditingController();
    final TextEditingController description = TextEditingController();
    bool smart = false;
    final TextEditingController rule = TextEditingController(text: 'duration>20m');
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext c, StateSetter setState) => AlertDialog(
          title: Text(l10n.t('playlists.new')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(controller: name, decoration: InputDecoration(labelText: l10n.t('playlists.name'))),
              const SizedBox(height: 10),
              TextField(
                controller: description,
                decoration: InputDecoration(labelText: l10n.t('playlists.description')),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.t('playlists.smart')),
                subtitle: Text(l10n.t('playlists.smartBody'), style: Theme.of(c).textTheme.bodySmall),
                value: smart,
                onChanged: (bool value) => setState(() => smart = value),
              ),
              if (smart)
                TextField(
                  controller: rule,
                  decoration: const InputDecoration(hintText: 'duration>20m && kind:video'),
                ),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l10n.t('common.cancel'))),
            FilledButton(
              onPressed: () async {
                if (name.text.trim().isEmpty) {
                  return;
                }
                await provider.create(
                  name.text.trim(),
                  description: description.text.trim().isEmpty ? null : description.text.trim(),
                  isSmart: smart,
                  smartQuery: smart ? rule.text.trim() : null,
                );
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                }
              },
              child: Text(l10n.t('common.save')),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    description.dispose();
    rule.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final PlaylistProvider provider = context.watch<PlaylistProvider>();
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 4),
          child: Row(
            children: <Widget>[
              Expanded(child: Text(l10n.t('playlists.title'), style: Theme.of(context).textTheme.titleMedium)),
              FilledButton.icon(
                onPressed: () => _create(context),
                icon: const Icon(Icons.add, size: 18),
                label: Text(l10n.t('playlists.new')),
              ),
            ],
          ),
        ),
        Expanded(
          child: provider.playlists.isEmpty
              ? EmptyState(
                  icon: Icons.queue_music,
                  title: l10n.t('playlists.empty'),
                  body: l10n.t('playlists.emptyBody'),
                )
              : ListView.builder(
                  itemCount: provider.playlists.length,
                  itemBuilder: (BuildContext context, int index) {
                    final Playlist playlist = provider.playlists[index];
                    return ListTile(
                      leading: Icon(playlist.isSmart ? Icons.auto_awesome : Icons.queue_music),
                      title: Text(playlist.name),
                      subtitle: Text(
                        <String>[
                          l10n.n('playlists.items', <String, Object>{'count': playlist.itemCount}),
                          if (playlist.isSmart) l10n.t('playlists.smart'),
                        ].join(' - '),
                      ),
                      trailing: IconButton(
                        tooltip: l10n.t('common.delete'),
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: () async {
                          final bool? confirmed = await showDialog<bool>(
                            context: context,
                            builder: (BuildContext ctx) => AlertDialog(
                              title: Text(l10n.t('playlists.deleteConfirm')),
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
                          if (confirmed ?? false) {
                            await provider.delete(playlist.id);
                          }
                        },
                      ),
                      onTap: () async {
                        await provider.loadItems(playlist.id);
                        if (!context.mounted) {
                          return;
                        }
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (BuildContext ctx) => PlaylistDetailScreen(
                              playlist: playlist,
                              onOpenPlayer: widget.onOpenPlayer,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}
