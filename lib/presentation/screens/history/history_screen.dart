import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/entities/library_entities.dart';
import '../../../domain/entities/media_item.dart';
import '../../providers/library_provider.dart';
import '../../providers/player_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/media_tile.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.onOpenPlayer});

  final VoidCallback onOpenPlayer;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await context.read<LibraryProvider>().refreshHistory();
      if (mounted) {
        setState(() => _loading = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final LibraryProvider library = context.watch<LibraryProvider>();
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
          child: Row(
            children: <Widget>[
              Expanded(child: Text(l10n.t('history.title'), style: Theme.of(context).textTheme.titleMedium)),
              TextButton.icon(
                onPressed: library.historyItems.isEmpty
                    ? null
                    : () async {
                        final bool? confirmed = await showDialog<bool>(
                          context: context,
                          builder: (BuildContext ctx) => AlertDialog(
                            title: Text(l10n.t('history.clearConfirm')),
                            actions: <Widget>[
                              TextButton(
                                onPressed: () => Navigator.of(ctx).pop(false),
                                child: Text(l10n.t('common.cancel')),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.of(ctx).pop(true),
                                child: Text(l10n.t('common.clear')),
                              ),
                            ],
                          ),
                        );
                        if (confirmed ?? false) {
                          await library.clearHistory();
                        }
                      },
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: Text(l10n.t('history.clear')),
              ),
            ],
          ),
        ),
        Expanded(
          child: library.historyItems.isEmpty
              ? EmptyState(
                  icon: Icons.history,
                  title: l10n.t('history.empty'),
                  body: l10n.t('history.emptyBody'),
                )
              : ListView.builder(
                  itemCount: library.historyItems.length,
                  itemBuilder: (BuildContext context, int index) {
                    final MediaItem item = library.historyItems[index];
                    final WatchHistoryEntry? entry = library.historyFor(item.id);
                    return MediaTile(
                      item: item,
                      showThumbnail: false,
                      subtitle: <String>[
                        if (entry != null)
                          '${Formatters.durationFromMs(entry.positionMs)} / ${Formatters.durationFromMs(entry.durationMs)}',
                        if (entry != null) Formatters.relative(entry.updatedAt, Localizations.localeOf(context).toString()),
                      ].join(' - '),
                      trailing: IconButton(
                        tooltip: l10n.t('history.remove'),
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => library.removeFromHistory(item.id),
                      ),
                      onTap: () async {
                        await context.read<PlayerProvider>().playItem(item, queue: library.historyItems, index: index);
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
