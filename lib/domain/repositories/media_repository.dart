import '../entities/media_item.dart';

enum MediaSort { recent, title, duration }

abstract class MediaRepository {
  Future<List<MediaItem>> list({MediaKind? kind, MediaSort sort = MediaSort.recent, int? limit, int offset = 0});
  Future<MediaItem?> byId(String id);
  Future<MediaItem?> findBySource(MediaSourceType type, String sourceId);
  Future<List<MediaItem>> search(String query, {int limit = 50});
  Future<void> upsert(MediaItem item);
  Future<void> upsertMany(List<MediaItem> items);
  Future<void> delete(String id);
  Future<int> count({MediaKind? kind});
  Future<List<MediaItem>> withLocalFiles();
  Future<List<MediaItem>> byDurationAtLeast(int milliseconds, {int limit = 100});
  Future<List<String>> distinctAuthors({int limit = 30});

  /// Points a library entry at a new file, used when the vault moves it.
  Future<void> replaceLocalPath(String oldPath, String newPath);

  /// Drops the entries whose file is gone.
  Future<void> deleteWhereLocalPath(String path);
}
