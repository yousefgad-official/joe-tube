import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/utils/formatters.dart';
import '../../../domain/entities/vault_file.dart';
import '../../providers/vault_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/storage_permission_gate.dart';

/// The vault: files the user kept private. They stay on the phone, they are just
/// not in the playback tab until they are unlocked again.
class VaultScreen extends StatefulWidget {
  const VaultScreen({super.key});

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _lock() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final VaultProvider vault = context.read<VaultProvider>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    // The system picker hands over the file the user chose, so a refused media
    // permission explains itself but must not stop the import: asking is help,
    // not a gate.
    await ensureStoragePermission(context);
    final List<PlatformFile> picked = await FilePicker.pickFiles(type: FileType.media);
    if (picked.isEmpty) {
      return;
    }
    int locked = 0;
    for (final PlatformFile file in picked) {
      final String? path = file.path;
      if (path == null) {
        continue;
      }
      if (await vault.lock(path)) {
        locked++;
      }
    }
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.n('vault.lockedCount', <String, Object>{'count': locked}))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final VaultProvider vault = context.watch<VaultProvider>();
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _lock,
        icon: const Icon(Icons.lock_outline),
        label: Text(l10n.t('vault.lock')),
      ),
      body: Column(
        children: <Widget>[
          TabBar(
            controller: _tabs,
            tabs: <Widget>[
              Tab(text: '${l10n.t('downloads.videos')} (${vault.videos.length})'),
              Tab(text: '${l10n.t('downloads.music')} (${vault.music.length})'),
              Tab(text: '${l10n.t('vault.images')} (${vault.images.length})'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: <Widget>[
                _list(context, vault, vault.videos, l10n),
                _list(context, vault, vault.music, l10n),
                _list(context, vault, vault.images, l10n),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(BuildContext context, VaultProvider vault, List<VaultFile> files, AppLocalizations l10n) {
    if (vault.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (files.isEmpty) {
      return EmptyState(
        icon: Icons.folder_special_outlined,
        title: l10n.t('vault.emptyTitle'),
        body: l10n.t('vault.emptyBody'),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: files.length,
      separatorBuilder: (BuildContext context, int index) => const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        final VaultFile file = files[index];
        return ListTile(
          leading: Icon(file.isAudio ? Icons.music_note : Icons.lock_outline),
          title: Text(file.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text(Formatters.bytes(file.sizeBytes)),
          trailing: TextButton(
            onPressed: () => vault.unlock(file.id),
            child: Text(l10n.t('vault.unlock')),
          ),
        );
      },
    );
  }
}
