import '../../core/utils/id_generator.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/playlist.dart';
import '../../domain/repositories/playlist_repository.dart';
import '../database/app_database.dart';
import '../database/dao/playlist_dao.dart';

class SqlitePlaylistRepository implements PlaylistRepository {
  SqlitePlaylistRepository(this._database);

  final AppDatabase _database;

  Future<PlaylistDao> get _dao async => PlaylistDao(await _database.database);

  @override
  Future<List<Playlist>> all() async => (await _dao).all();

  @override
  Future<Playlist?> byId(String id) async => (await _dao).byId(id);

  @override
  Future<String> create({
    required String name,
    String? description,
    bool isSmart = false,
    String? smartQuery,
  }) async {
    final String id = IdGenerator.next('pl');
    await (await _dao).insert(Playlist(
      id: id,
      name: name,
      description: description,
      isSmart: isSmart,
      smartQuery: smartQuery,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ));
    return id;
  }

  @override
  Future<void> rename(String id, String name, {String? description}) async {
    final PlaylistDao dao = await _dao;
    final Playlist? existing = await dao.byId(id);
    if (existing == null) {
      return;
    }
    await dao.update(existing.copyWith(name: name, description: description));
  }

  @override
  Future<void> delete(String id) async => (await _dao).delete(id);

  @override
  Future<List<MediaItem>> items(String playlistId) async => (await _dao).itemsOf(playlistId);

  @override
  Future<void> addItem(String playlistId, String mediaId) async => (await _dao).addItem(playlistId, mediaId);

  @override
  Future<void> removeItem(String playlistId, String mediaId) async =>
      (await _dao).removeItem(playlistId, mediaId);

  @override
  Future<void> reorder(String playlistId, List<String> mediaIdsInOrder) async =>
      (await _dao).reorder(playlistId, mediaIdsInOrder);

  @override
  Future<List<MediaItem>> duplicates(String playlistId) async => (await _dao).duplicates(playlistId);

  @override
  Future<int> removeDuplicates(String playlistId) async => (await _dao).removeDuplicates(playlistId);

  @override
  Future<List<Map<String, Object?>>> exportJson() async => (await _dao).exportAll();

  @override
  Future<int> importJson(List<Map<String, Object?>> data) async => (await _dao).importAll(data);
}
