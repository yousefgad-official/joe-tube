import '../../domain/entities/library_entities.dart';
import '../../domain/repositories/local_media_repository.dart';
import '../database/app_database.dart';
import '../database/dao/local_media_dao.dart';

class SqliteLocalMediaRepository implements LocalMediaRepository {
  SqliteLocalMediaRepository(this._database);

  final AppDatabase _database;

  Future<LocalFileDao> get _files async => LocalFileDao(await _database.database);
  Future<AudioMetadataDao> get _metadata async => AudioMetadataDao(await _database.database);

  @override
  Future<List<LocalFile>> allFiles() async => (await _files).all();

  @override
  Future<LocalFile?> fileByPath(String path) async => (await _files).byPath(path);

  @override
  Future<void> addFile(LocalFile file) async => (await _files).insert(file);

  @override
  Future<void> deleteFile(String id) async => (await _files).delete(id);

  @override
  Future<AudioMetadata?> metadata(String mediaId) async => (await _metadata).byMedia(mediaId);

  @override
  Future<void> saveMetadata(AudioMetadata metadata) async => (await _metadata).upsert(metadata);

  @override
  Future<List<AudioMetadata>> allMetadata() async => (await _metadata).all();
}
