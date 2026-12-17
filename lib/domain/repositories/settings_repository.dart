import '../entities/app_settings.dart';

abstract class SettingsRepository {
  Future<AppSettings> load();
  Future<void> save(AppSettings settings);
  Future<void> reset();
  Future<void> setValue(String key, String value);
  Future<Map<String, String>> raw();
}
