import 'package:flutter/material.dart';

import '../../../core/utils/error_text.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/entities/library_entities.dart';
import '../../providers/storage_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/storage_bar.dart';

class StorageScreen extends StatefulWidget {
  const StorageScreen({super.key});

  @override
  State<StorageScreen> createState() => _StorageScreenState();
}

class _StorageScreenState extends State<StorageScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<StorageProvider>().refresh());
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final StorageProvider provider = context.watch<StorageProvider>();
    final ThemeData theme = Theme.of(context);
    final StorageReport? report = provider.report;
    if (provider.error != null && report == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(provider.error!, textAlign: TextAlign.center),
        ),
      );
    }

    if (provider.loading && report == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (report == null) {
      return EmptyState(
        icon: Icons.storage_outlined,
        title: l10n.t('storage.title'),
        body: l10n.t('common.error'),
        action: FilledButton(onPressed: provider.refresh, child: Text(l10n.t('common.refresh'))),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Text(l10n.t('storage.used'), style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Text(Formatters.bytes(report.totalBytes), style: theme.textTheme.headlineSmall),
        const SizedBox(height: 12),
        StorageBar(
          videos: report.videosBytes,
          audio: report.audioBytes,
          other: report.otherBytes,
          cache: report.cacheBytes,
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _row(theme, l10n.t('storage.videos'), Formatters.bytes(report.videosBytes)),
                _row(theme, l10n.t('storage.audio'), Formatters.bytes(report.audioBytes)),
                _row(theme, l10n.t('storage.other'), Formatters.bytes(report.otherBytes)),
                _row(theme, l10n.t('storage.cache'), Formatters.bytes(report.cacheBytes)),
                _row(
                  theme,
                  l10n.t('storage.available'),
                  report.freeBytes > 0 ? Formatters.bytes(report.freeBytes) : '--',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: <Widget>[
            OutlinedButton.icon(
              onPressed: () async {
                // Reading the cache folder can fail (an unmounted volume, a
                // locked file): that has to reach the screen, not disappear.
                final int freed;
                try {
                  freed = await provider.cleanTemporary();
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(ErrorText.friendly(error))),
                    );
                  }
                  return;
                }
                if (!context.mounted) {
                  return;
                }
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      freed == 0
                          ? l10n.t('storage.nothingToClean')
                          : l10n.n('storage.cleanupDone', <String, Object>{'size': Formatters.bytes(freed)}),
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.cleaning_services_outlined, size: 18),
              label: Text(l10n.t('storage.cleanup')),
            ),
            OutlinedButton.icon(
              onPressed: report.duplicateGroups.isEmpty
                  ? null
                  : () async {
                      // Deleting files is permanent, so it asks first and says
                      // how many files and how many bytes are about to go.
                      final int files = report.duplicateGroups.fold<int>(0, (int sum, List<StorageFile> group) => sum + group.length - 1);
                      final int bytes = report.duplicateGroups.fold<int>(0, (int sum, List<StorageFile> group) => sum + group.skip(1).fold<int>(0, (int inner, StorageFile file) => inner + file.sizeBytes));
                      final bool? confirmed = await showDialog<bool>(
                        context: context,
                        builder: (BuildContext ctx) => AlertDialog(
                          title: Text(l10n.t('storage.removeDuplicates')),
                          content: Text(l10n.n('storage.removeDuplicatesConfirm', <String, Object>{
                            'count': files,
                            'size': Formatters.bytes(bytes),
                          })),
                          actions: <Widget>[
                            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.t('common.cancel'))),
                            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l10n.t('common.delete'))),
                          ],
                        ),
                      );
                      if (confirmed != true) {
                        return;
                      }
                      final int freed = await provider.deleteDuplicates();
                      if (!context.mounted) {
                        return;
                      }
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            l10n.n('storage.cleanupDone', <String, Object>{'size': Formatters.bytes(freed)}),
                          ),
                        ),
                      );
                    },
              icon: const Icon(Icons.content_copy_outlined, size: 18),
              label: Text(l10n.t('storage.removeDuplicates')),
            ),
            IconButton(
              tooltip: l10n.t('a11y.refresh'),
              onPressed: provider.refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          l10n.n('storage.duplicatesFound', <String, Object>{'count': report.duplicateGroups.length}),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 18),
        Text(l10n.t('storage.largest'), style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        for (final StorageFile file in report.largestFiles)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: <Widget>[
                Expanded(child: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                Text(Formatters.bytes(file.sizeBytes), style: theme.textTheme.bodySmall),
              ],
            ),
          ),
      ],
    );
  }

  Widget _row(ThemeData theme, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
          Text(value, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}
