import '../entities/library_entities.dart';

abstract class StorageRepository {
  Future<StorageReport> report();
  Future<int> cleanTemporaryFiles();
  Future<int> deleteDuplicateFiles();
}
