import 'package:sqflite/sqflite.dart';

import '../../domain/entities/vault_file.dart';
import '../database/app_database.dart';

/// The vault: files the user locked away.
///
/// This repository only records which files are private. The move itself lives
/// in VaultProvider.lock: the file is moved into `<support>/vault/`, its
/// local_path is updated, and the library stops showing it. So a vaulted file is
/// really out of the gallery's way, not merely flagged.
class SqliteVaultRepository {
  SqliteVaultRepository(this._database);

  final AppDatabase _database;

  Future<List<VaultFile>> all() async {
    final Database db = await _database.database;
    final List<Map<String, Object?>> rows = await db.query('vault_files', orderBy: 'added_at DESC');
    return rows.map(VaultFile.fromRow).toList(growable: false);
  }

  Future<void> lock(VaultFile file) async {
    final Database db = await _database.database;
    await db.insert('vault_files', file.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> unlock(String id) async {
    final Database db = await _database.database;
    await db.delete('vault_files', where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// The paths that are locked, so the playback list can leave them out.
  Future<Set<String>> lockedPaths() async {
    final List<VaultFile> files = await all();
    return files.map((VaultFile f) => f.filePath).toSet();
  }
}
