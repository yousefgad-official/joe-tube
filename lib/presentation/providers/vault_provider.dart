import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../app_services.dart';
import '../../core/utils/id_generator.dart';
import '../../core/utils/logger.dart';
import '../../domain/entities/vault_file.dart';

/// The vault screen's state: what is locked, and locking or unlocking a file.
class VaultProvider extends ChangeNotifier {
  VaultProvider(this._services);

  final AppServices _services;

  List<VaultFile> _files = <VaultFile>[];
  bool _loading = false;
  String? _error;

  List<VaultFile> get files => List<VaultFile>.unmodifiable(_files);

  bool get loading => _loading;

  String? get error => _error;

  List<VaultFile> get videos => _files.where((VaultFile f) => !f.isAudio && !f.isImage).toList(growable: false);

  List<VaultFile> get music => _files.where((VaultFile f) => f.isAudio).toList(growable: false);

  List<VaultFile> get images => _files.where((VaultFile f) => f.isImage).toList(growable: false);

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _files = await _services.vaultRepository.all();
    } catch (error) {
      _error = '$error';
      AppLogger.instance.error('Could not read the vault', error);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Locks a file that is already on the phone. Nothing is moved or copied: the
  /// row is what keeps it out of the playback list.
  Future<bool> lock(String path, {String? title}) async {
    try {
      final File file = File(path);
      if (!await file.exists()) {
        return false;
      }
      final int size = await file.length();
      final String name = title ?? path.split(Platform.pathSeparator).last;
      await _services.vaultRepository.lock(
        VaultFile(
          id: IdGenerator.next('vault'),
          title: name,
          filePath: path,
          isAudio: _looksAudio(path),
          sizeBytes: size,
          addedAt: DateTime.now(),
        ),
      );
      await load();
      return true;
    } catch (error) {
      AppLogger.instance.error('Could not lock a file', error);
      return false;
    }
  }

  Future<void> unlock(String id) async {
    await _services.vaultRepository.unlock(id);
    await load();
  }

  /// True when the file is locked, so a list can leave it out.
  bool isLocked(String path) => _files.any((VaultFile f) => f.filePath == path);

  static bool _looksAudio(String path) {
    final String lower = path.toLowerCase();
    return <String>['.mp3', '.m4a', '.aac', '.wav', '.flac', '.opus', '.ogg']
        .any((String ext) => lower.endsWith(ext));
  }
}
