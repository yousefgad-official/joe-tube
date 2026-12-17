import '../entities/library_entities.dart';

abstract class LibraryRepository {
  Future<List<WatchHistoryEntry>> history({int limit = 100});
  Future<WatchHistoryEntry?> historyFor(String mediaId);
  Future<void> saveProgress({required String mediaId, required int positionMs, required int durationMs});
  Future<void> removeHistory(String mediaId);
  Future<void> clearHistory();

  Future<List<Favorite>> favorites();
  Future<bool> isFavorite(String mediaId);
  Future<void> setFavorite(String mediaId, bool value);

  Future<void> addSearch(String query);
  Future<List<SearchHistoryEntry>> recentSearches({int limit = 12});
  Future<void> clearSearches();
}
