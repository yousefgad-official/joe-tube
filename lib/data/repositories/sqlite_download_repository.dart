import '../../domain/entities/download_task.dart';
import '../../domain/repositories/download_repository.dart';
import '../database/app_database.dart';
import '../database/dao/download_dao.dart';

class SqliteDownloadRepository implements DownloadRepository {
  SqliteDownloadRepository(this._database);

  final AppDatabase _database;

  Future<DownloadDao> get _dao async => DownloadDao(await _database.database);

  @override
  Future<List<DownloadTask>> all() async => (await _dao).all();

  @override
  Future<DownloadTask?> byId(String id) async => (await _dao).byId(id);

  @override
  Future<void> upsert(DownloadTask task) async => (await _dao).upsert(task);

  @override
  Future<void> delete(String id) async => (await _dao).delete(id);

  @override
  Future<void> clearFinished() async => (await _dao).clearFinished();

  @override
  Future<DownloadTask?> nextQueued() async => (await _dao).nextQueued();

  @override
  Future<List<DownloadTask>> byStatus(DownloadStatus status) async => (await _dao).byStatus(status);

  @override
  Future<bool> existsCompletedForUrl(String url) async => (await _dao).existsCompletedForUrl(url);

  @override
  Future<int> totalDownloadedBytes() async => (await _dao).totalDownloadedBytes();

  @override
  Future<int> recoverInterrupted() async => (await _dao).recoverInterrupted();
}
