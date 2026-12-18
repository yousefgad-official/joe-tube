import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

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

  /// Locks a file by moving it into the app's own storage, where no gallery, no
  /// file manager and no other app can list it, and pointing the library entry
  /// at the new path so playback still works from inside the vault.
  Future<bool> lock(String path, {String? title}) async {
    try {
      final File file = File(path);
      if (!await file.exists()) {
        return false;
      }
      final Directory vaultDir = await _vaultDirectory();
      final String name = title ?? path.split(Platform.pathSeparator).last;
      final String id = IdGenerator.next('vault');
      final File moved = File(p.join(vaultDir.path, '$id-${p.basename(path)}'));
      final File stored = await _move(file, moved);
      final int size = await stored.length();
      await _services.mediaRepository.replaceLocalPath(path, stored.path);
      await _services.vaultRepository.lock(
        VaultFile(
          id: id,
          title: name,
          filePath: stored.path,
          isAudio: _looksAudio(path),
          sizeBytes: size,
          addedAt: DateTime.now(),
          originalPath: path,
        ),
      );
      await load();
      return true;
    } catch (error) {
      AppLogger.instance.error('Could not lock a file', error);
      return false;
    }
  }

  /// Unlocks by putting the file back where the user had it. If that place is
  /// gone, the file stays in the vault's folder and the row is still removed, so
  /// the user is never left with a row pointing at nothing.
  Future<void> unlock(String id) async {
    final VaultFile? file = _files.where((VaultFile f) => f.id == id).firstOrNull;
    if (file != null) {
      final String? original = file.originalPath;
      if (original != null) {
        try {
          final File source = File(file.filePath);
          if (await source.exists()) {
            final Directory target = Directory(p.dirname(original));
            await target.create(recursive: true);
            final File restored = await _move(source, File(original));
            await _services.mediaRepository.replaceLocalPath(file.filePath, restored.path);
          }
        } catch (error) {
          AppLogger.instance.warning('Could not move a vault file back', error);
        }
      }
    }
    await _services.vaultRepository.unlock(id);
    await load();
  }

  Future<Directory> _vaultDirectory() async {
    final Directory support = await _services.paths.supportDirectory();
    final Directory dir = Directory(p.join(support.path, 'vault'));
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// rename() only works inside one filesystem, and the phone's Downloads folder
  /// is often a different one, so a cross-device move falls back to copy+delete.
  Future<File> _move(File source, File target) async {
    try {
      return await source.rename(target.path);
    } on FileSystemException {
      await target.parent.create(recursive: true);
      await source.copy(target.path);
      await source.delete();
      return target;
    }
  }

  /// True when the file is locked, so a list can leave it out.
  bool isLocked(String path) => _files.any((VaultFile f) => f.filePath == path);

  static bool _looksAudio(String path) {
    final String lower = path.toLowerCase();
    return <String>['.mp3', '.m4a', '.aac', '.wav', '.flac', '.opus', '.ogg']
        .any((String ext) => lower.endsWith(ext));
  }
}
