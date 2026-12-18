import '../entities/media_item.dart';
import '../entities/playlist.dart';

abstract class PlaylistRepository {
  Future<List<Playlist>> all();
  Future<Playlist?> byId(String id);
  Future<String> create({required String name, String? description, bool isSmart = false, String? smartQuery});
  Future<void> rename(String id, String name, {String? description});
  Future<void> delete(String id);
  Future<List<MediaItem>> items(String playlistId);
  Future<void> addItem(String playlistId, String mediaId);
  Future<void> removeItem(String playlistId, String mediaId);
  Future<void> reorder(String playlistId, List<String> mediaIdsInOrder);
  Future<List<MediaItem>> duplicates(String playlistId);
  Future<int> removeDuplicates(String playlistId);
  Future<List<Map<String, Object?>>> exportJson();
  Future<int> importJson(List<Map<String, Object?>> data);
}
