import '../../domain/entities/app_settings.dart';
import '../../domain/repositories/settings_repository.dart';
import '../database/app_database.dart';
import '../database/dao/settings_dao.dart';

class SqliteSettingsRepository implements SettingsRepository {
  SqliteSettingsRepository(this._database);

  final AppDatabase _database;

  Future<SettingsDao> get _dao async => SettingsDao(await _database.database);

  @override
  Future<AppSettings> load() async {
    final Map<String, String> raw = await (await _dao).readAll();
    return AppSettings.fromMap(raw);
  }

  @override
  Future<void> save(AppSettings settings) async {
    await (await _dao).writeAll(settings.toMap());
  }

  @override
  Future<void> reset() async {
    await (await _dao).clear();
  }

  @override
  Future<void> setValue(String key, String value) async => (await _dao).write(key, value);

  @override
  Future<Map<String, String>> raw() async => (await _dao).readAll();
}
