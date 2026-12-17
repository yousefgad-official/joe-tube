import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';

class SleepTimerSheet extends StatelessWidget {
  const SleepTimerSheet({super.key, required this.onSelected});

  final ValueChanged<Duration?> onSelected;

  static const List<int> minutes = <int>[5, 10, 15, 30, 45, 60, 90];

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l10n.t('player.sleepTimer'), style: Theme.of(context).textTheme.titleMedium),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: <Widget>[
                for (final int value in minutes)
                  ListTile(
                    title: Text('$value ${l10n.t('unit.minutes')}'),
                    onTap: () => onSelected(Duration(minutes: value)),
                  ),
                ListTile(
                  leading: const Icon(Icons.timer_off_outlined),
                  title: Text(l10n.t('common.off')),
                  onTap: () => onSelected(null),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
