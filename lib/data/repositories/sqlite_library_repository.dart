import '../../domain/entities/library_entities.dart';
import '../../domain/repositories/library_repository.dart';
import '../database/app_database.dart';
import '../database/dao/library_dao.dart';

class SqliteLibraryRepository implements LibraryRepository {
  SqliteLibraryRepository(this._database);

  final AppDatabase _database;

  Future<HistoryDao> get _history async => HistoryDao(await _database.database);
  Future<FavoritesDao> get _favorites async => FavoritesDao(await _database.database);
  Future<SearchDao> get _search async => SearchDao(await _database.database);

  @override
  Future<List<WatchHistoryEntry>> history({int limit = 100}) async => (await _history).recent(limit: limit);

  @override
  Future<WatchHistoryEntry?> historyFor(String mediaId) async => (await _history).forMedia(mediaId);

  @override
  Future<void> saveProgress({
    required String mediaId,
    required int positionMs,
    required int durationMs,
  }) async =>
      (await _history).save(mediaId: mediaId, positionMs: positionMs, durationMs: durationMs);

  @override
  Future<void> removeHistory(String mediaId) async => (await _history).remove(mediaId);

  @override
  Future<void> clearHistory() async => (await _history).clear();

  @override
  Future<List<Favorite>> favorites() async => (await _favorites).all();

  @override
  Future<bool> isFavorite(String mediaId) async => (await _favorites).contains(mediaId);

  @override
  Future<void> setFavorite(String mediaId, bool value) async => (await _favorites).set(mediaId, value);

  @override
  Future<void> addSearch(String query) async => (await _search).add(query);

  @override
  Future<List<SearchHistoryEntry>> recentSearches({int limit = 12}) async =>
      (await _search).recent(limit: limit);

  @override
  Future<void> clearSearches() async => (await _search).clear();
}
