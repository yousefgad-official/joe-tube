import 'package:sqflite_common/sqlite_api.dart';

import '../../../domain/entities/library_entities.dart';

class LocalFileDao {
  const LocalFileDao(this.db);

  final Database db;

  static const String table = 'local_files';

  Future<List<LocalFile>> all() async {
    final List<Map<String, Object?>> rows = await db.query(table, orderBy: 'added_at DESC');
    return rows.map(_fromRow).toList(growable: false);
  }

  LocalFile _fromRow(Map<String, Object?> row) => LocalFile(
        id: row['id']! as String,
        path: (row['path'] as String?) ?? '',
        sizeBytes: (row['size_bytes'] as num?)?.toInt() ?? 0,
        mimeType: (row['mime_type'] as String?) ?? 'application/octet-stream',
        addedAt: DateTime.tryParse((row['added_at'] as String?) ?? '') ?? DateTime.now(),
        mediaId: row['media_id'] as String?,
        checksum: row['checksum'] as String?,
      );

  Future<LocalFile?> byPath(String path) async {
    final List<Map<String, Object?>> rows =
        await db.query(table, where: 'path = ?', whereArgs: <Object?>[path], limit: 1);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  Future<void> insert(LocalFile file) async {
    await db.insert(
      table,
      <String, Object?>{
        'id': file.id,
        'media_id': file.mediaId,
        'path': file.path,
        'size_bytes': file.sizeBytes,
        'mime_type': file.mimeType,
        'added_at': file.addedAt.toIso8601String(),
        'checksum': file.checksum,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> delete(String id) async {
    await db.delete(table, where: 'id = ?', whereArgs: <Object?>[id]);
  }
}

class AudioMetadataDao {
  const AudioMetadataDao(this.db);

  final Database db;

  static const String table = 'audio_metadata';

  AudioMetadata _fromRow(Map<String, Object?> row) => AudioMetadata(
        mediaId: row['media_id']! as String,
        title: row['title'] as String?,
        artist: row['artist'] as String?,
        album: row['album'] as String?,
        coverPath: row['cover_path'] as String?,
        bitrateKbps: (row['bitrate_kbps'] as num?)?.toInt(),
        sampleRate: (row['sample_rate'] as num?)?.toInt(),
        channels: (row['channels'] as num?)?.toInt(),
        updatedAt: DateTime.tryParse((row['updated_at'] as String?) ?? ''),
      );

  Future<AudioMetadata?> byMedia(String mediaId) async {
    final List<Map<String, Object?>> rows =
        await db.query(table, where: 'media_id = ?', whereArgs: <Object?>[mediaId], limit: 1);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  Future<List<AudioMetadata>> all() async {
    final List<Map<String, Object?>> rows = await db.query(table);
    return rows.map(_fromRow).toList(growable: false);
  }

  Future<void> upsert(AudioMetadata metadata) async {
    await db.insert(
      table,
      <String, Object?>{
        'media_id': metadata.mediaId,
        'title': metadata.title,
        'artist': metadata.artist,
        'album': metadata.album,
        'cover_path': metadata.coverPath,
        'bitrate_kbps': metadata.bitrateKbps,
        'sample_rate': metadata.sampleRate,
        'channels': metadata.channels,
        'updated_at': (metadata.updatedAt ?? DateTime.now()).toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
