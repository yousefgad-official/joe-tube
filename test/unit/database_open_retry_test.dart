import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A factory that reports the file as locked for the first N opens, the way
/// sqflite does when two callers reach the same file during a cold start.
class _BusyFactory implements DatabaseFactory {
  _BusyFactory(this.busyOpens);

  int busyOpens;
  int opens = 0;

  @override
  Future<Database> openDatabase(String path, {OpenDatabaseOptions? options}) async {
    opens++;
    if (opens <= busyOpens) {
      throw DatabaseException(
        'database is locked (code 5 SQLITE_BUSY)',
        code: 5,
        sql: 'BEGIN EXCLUSIVE',
      );
    }
    return databaseFactoryFfi.openDatabase(path, options: options);
  }

  @override
  Future<String> getDatabasesPath() => databaseFactoryFfi.getDatabasesPath();

  @override
  Future<void> deleteDatabase(String path) => databaseFactoryFfi.deleteDatabase(path);

  @override
  Future<bool> databaseExists(String path) => databaseFactoryFfi.databaseExists(path);

  @override
  Future<void> setDatabasesPath(String path) {}

  @override
  DatabaseFactory get debugFactory => this;
}

void main() {
  setUpAll(sqfliteFfiInit);

  test('a locked database is retried instead of failing the app', () async {
    final _BusyFactory factory = _BusyFactory(2);
    final AppDatabase database = AppDatabase(
      factory: factory,
      overridePath: inMemoryDatabasePath,
    );

    final Database db = await database.database;

    expect(db.isOpen, isTrue);
    expect(factory.opens, 3, reason: 'two locked opens, then the real one');
    await database.close();
  });

  test('a database that stays locked still fails with one clear error', () async {
    final _BusyFactory factory = _BusyFactory(100);
    final AppDatabase database = AppDatabase(
      factory: factory,
      overridePath: inMemoryDatabasePath,
    );

    await expectLater(database.database, throwsA(isA<Exception>()));
    expect(factory.opens, 6, reason: 'the retry budget is six opens');
  });
}
