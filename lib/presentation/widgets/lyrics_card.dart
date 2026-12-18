import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';
import '../../data/lyrics/lyrics_service.dart';

/// The words of the song that is playing, in a card under the controls, the way
/// the reference app's music screen shows them. A song with no lyrics says so
/// once instead of leaving an empty box on the screen.
class LyricsCard extends StatefulWidget {
  const LyricsCard({super.key, required this.title, this.artist, this.service});

  final String title;
  final String? artist;
  final LyricsService? service;

  @override
  State<LyricsCard> createState() => _LyricsCardState();
}

class _LyricsCardState extends State<LyricsCard> {
  late final LyricsService _service = widget.service ?? LyricsService();
  List<String>? _lines;
  bool _loading = true;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant LyricsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.title != widget.title) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _lines = null;
    });
    final List<String>? lines = await _service.fetch(title: widget.title, artist: widget.artist);
    if (!mounted) {
      return;
    }
    setState(() {
      _lines = lines;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(child: Text(l10n.t('lyrics.title'), style: theme.textTheme.titleSmall)),
                if ((_lines?.isNotEmpty ?? false))
                  TextButton(
                    onPressed: () => setState(() => _expanded = !_expanded),
                    child: Text(l10n.t(_expanded ? 'lyrics.less' : 'lyrics.more')),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (_loading)
              Row(
                children: <Widget>[
                  const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 10),
                  Text(l10n.t('lyrics.loading'), style: theme.textTheme.bodySmall),
                ],
              )
            else if (_lines == null || _lines!.isEmpty)
              Text(l10n.t('lyrics.none'), style: theme.textTheme.bodySmall)
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (final String line in _expanded ? _lines! : _lines!.take(6))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(line, style: theme.textTheme.bodyMedium),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
