import 'package:flutter/material.dart';

/// The scrollable tab strip the reference app keeps under the search field:
/// title-case labels, and an accent underline inset to the label it belongs to.
class CategoryStrip extends StatelessWidget {
  const CategoryStrip({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  /// The width the label itself takes, so the underline matches it.
  static double _measure(BuildContext context, String label, TextStyle style) {
    final TextPainter painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    return painter.width;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: labels.length,
        separatorBuilder: (BuildContext context, int index) => const SizedBox(width: 22),
        itemBuilder: (BuildContext context, int index) {
          final bool active = index == selected;
          final TextStyle labelStyle = (theme.textTheme.titleSmall ?? const TextStyle()).copyWith(
            fontSize: 14,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? theme.colorScheme.onSurface : theme.colorScheme.onSurfaceVariant,
          );
          return InkWell(
            onTap: () => onSelected(index),
            // A tab is a touch target, not just its text: 48dp of height and a
            // padded width, so a thumb can hit it.
            child: Container(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(labels[index], style: labelStyle),
                  const SizedBox(height: 6),
                  // Exactly as wide as the label it belongs to, and it grows
                  // into place instead of jumping.
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    height: 3,
                    width: active
                        ? (_measure(context, labels[index], labelStyle) + 6)
                        : 0,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
