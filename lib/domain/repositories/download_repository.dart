import '../entities/download_task.dart';

abstract class DownloadRepository {
  Future<List<DownloadTask>> all();
  Future<DownloadTask?> byId(String id);
  Future<void> upsert(DownloadTask task);
  Future<void> delete(String id);
  Future<void> clearFinished();
  Future<DownloadTask?> nextQueued();
  Future<List<DownloadTask>> byStatus(DownloadStatus status);
  Future<bool> existsCompletedForUrl(String url);
  Future<int> totalDownloadedBytes();

  /// Flips tasks left in running/merging by a crash back to paused.
  Future<int> recoverInterrupted();
}
