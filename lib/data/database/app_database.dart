import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common/sqlite_api.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/app_exception.dart' as app_error;
import '../../core/utils/logger.dart';
import 'migrations/migrations.dart';

/// Single SQLite connection for the whole app.
///
/// Android uses the sqflite plugin factory; Windows, macOS and Linux use the
/// FFI factory, which bundles SQLite. Tests replace [instance] with an
/// in-memory database.
class AppDatabase {
  AppDatabase({DatabaseFactory? factory, String? overridePath, this.migrations = allMigrations})
      : _factory = factory,
        _overridePath = overridePath;

  static AppDatabase instance = AppDatabase();

  final DatabaseFactory? _factory;
  final String? _overridePath;
  final List<Migration> migrations;

  Database? _db;
  bool _initialised = false;

  /// In-flight open. Two callers that arrive before the first open finishes
  /// must share it: two concurrent openDatabase calls on the same file make
  /// sqflite fail with "database is locked (code 5 SQLITE_BUSY)" on Android.
  Future<Database>? _opening;

  Future<Database> get database async {
    final Database? existing = _db;
    if (existing != null && existing.isOpen) {
      return existing;
    }
    final Future<Database>? inFlight = _opening;
    if (inFlight != null) {
      return inFlight;
    }
    final Future<Database> pending = _open();
    _opening = pending;
    try {
      return await pending;
    } finally {
      _opening = null;
    }
  }

  Future<void> init() async {
    if (_initialised) {
      return;
    }
    await database;
    _initialised = true;
  }

  String? get currentPath => _db?.path;

  Future<Database> _open() async {
    try {
      final DatabaseFactory factory = _factory ?? _resolveFactory();
      final String path = _overridePath ?? await _resolvePath();
      final Database db = await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: AppConstants.databaseVersion,
          onConfigure: (Database db) async {
            await db.execute('PRAGMA foreign_keys = ON');
          },
          onCreate: (Database db, int version) async {
            await const MigrationRunner(allMigrations).run(db, 0, version);
          },
          onUpgrade: (Database db, int oldVersion, int newVersion) async {
            AppLogger.instance.info('Migrating database $oldVersion -> $newVersion');
            await const MigrationRunner(allMigrations).run(db, oldVersion, newVersion);
          },
          onDowngrade: (Database db, int oldVersion, int newVersion) async {
            AppLogger.instance.warning('Downgrade requested $oldVersion -> $newVersion; keeping schema');
          },
        ),
      );
      _db = db;
      return db;
    } catch (error) {
      AppLogger.instance.error('Could not open the database', error);
      throw app_error.DatabaseException('Could not open the local database', details: '$error');
    }
  }

  DatabaseFactory _resolveFactory() {
    if (Platform.isAndroid || Platform.isIOS) {
      return sqflite.databaseFactory;
    }
    sqfliteFfiInit();
    return databaseFactoryFfi;
  }

  Future<String> _resolvePath() async {
    if (Platform.isAndroid) {
      final String base = await sqflite.getDatabasesPath();
      return p.join(base, AppConstants.databaseName);
    }
    final Directory dir = await getApplicationSupportDirectory();
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return p.join(dir.path, AppConstants.databaseName);
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
    _initialised = false;
  }

  /// Used by tests and by restore flows that swap the connection.
  void overrideConnection(Database db) {
    _db = db;
  }
}
