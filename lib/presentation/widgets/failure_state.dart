import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';

/// The screen when something failed and there is nothing to show.
///
/// An empty list with no words is not an acceptable answer: this says what
/// happened in Arabic, offers a retry, and keeps the raw text behind «تفاصيل».
class FailureState extends StatelessWidget {
  const FailureState({
    super.key,
    required this.message,
    required this.onRetry,
    this.details,
    this.icon = Icons.cloud_off,
  });

  final String message;
  final VoidCallback onRetry;
  final String? details;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 44, color: theme.colorScheme.error),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              alignment: WrapAlignment.center,
              children: <Widget>[
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(l10n.t('common.retry')),
                ),
                if (details != null && details!.isNotEmpty)
                  OutlinedButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (BuildContext ctx) => AlertDialog(
                        title: Text(l10n.t('common.details')),
                        content: SingleChildScrollView(child: SelectableText(details!)),
                        actions: <Widget>[
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            child: Text(l10n.t('common.close')),
                          ),
                        ],
                      ),
                    ),
                    child: Text(l10n.t('common.details')),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
