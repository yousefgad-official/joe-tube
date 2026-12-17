import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';

class StorageBar extends StatelessWidget {
  const StorageBar({
    super.key,
    required this.videos,
    required this.audio,
    required this.other,
    required this.cache,
  });

  final int videos;
  final int audio;
  final int other;
  final int cache;

  @override
  Widget build(BuildContext context) {
    final int total = videos + audio + other + cache;
    final ThemeData theme = Theme.of(context);
    if (total <= 0) {
      return Text(Formatters.bytes(0), style: theme.textTheme.bodySmall);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 10,
            child: Row(
              children: <Widget>[
                Expanded(flex: _flex(videos, total), child: Container(color: AppColors.orange)),
                Expanded(flex: _flex(audio, total), child: Container(color: AppColors.orangeBright)),
                Expanded(flex: _flex(other, total), child: Container(color: AppColors.orangeDeep)),
                Expanded(flex: _flex(cache, total), child: Container(color: AppColors.silver)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: <Widget>[
            _legend(theme, AppColors.orange, Formatters.bytes(videos)),
            _legend(theme, AppColors.orangeBright, Formatters.bytes(audio)),
            _legend(theme, AppColors.orangeDeep, Formatters.bytes(other)),
            _legend(theme, AppColors.silver, Formatters.bytes(cache)),
          ],
        ),
      ],
    );
  }

  int _flex(int value, int total) {
    if (total <= 0) {
      return 1;
    }
    final int flex = ((value / total) * 1000).round();
    return flex <= 0 ? 1 : flex;
  }

  Widget _legend(ThemeData theme, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
