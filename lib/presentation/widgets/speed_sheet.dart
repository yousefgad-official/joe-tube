import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';

class SpeedSheet extends StatelessWidget {
  const SpeedSheet({super.key, required this.current, required this.onSelected});

  final double current;
  final ValueChanged<double> onSelected;

  static const List<double> speeds = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0];

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l10n.t('player.speed'), style: Theme.of(context).textTheme.titleMedium),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: speeds.length,
              itemBuilder: (BuildContext context, int index) {
                final double speed = speeds[index];
                final bool selected = (speed - current).abs() < 0.01;
                return ListTile(
                  title: Text('${speed}x'),
                  trailing: selected ? const Icon(Icons.check, size: 20) : null,
                  onTap: () => onSelected(speed),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
