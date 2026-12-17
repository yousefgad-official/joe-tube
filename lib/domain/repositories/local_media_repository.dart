import '../entities/library_entities.dart';

abstract class LocalMediaRepository {
  Future<List<LocalFile>> allFiles();
  Future<LocalFile?> fileByPath(String path);
  Future<void> addFile(LocalFile file);
  Future<void> deleteFile(String id);
  Future<AudioMetadata?> metadata(String mediaId);
  Future<void> saveMetadata(AudioMetadata metadata);
  Future<List<AudioMetadata>> allMetadata();
}
