import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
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

  /// sqflite refuses a second open of the same file while the first one is
  /// still creating or upgrading it, and reports that as SQLITE_BUSY. The open
  /// is retried instead of failing the whole app: on a cold start the first
  /// frame can ask for the database before the schema work has finished.
  ///
  /// The budget is the full [DatabaseOpenRetry.defaultAttempts] on purpose.
  /// A cold start on a slow phone was measured holding the lock for longer than
  /// six attempts (about four seconds) cover, and the app then came up with no
  /// database at all: empty history, empty downloads, and taps that did nothing
  /// because every repository call threw. Twenty attempts with a growing wait
  /// ride that out.
  static const int _openAttempts = DatabaseOpenRetry.defaultAttempts;

  Future<Database> _open() async {
    try {
      return await DatabaseOpenRetry.run<Database>(_openOnce, attempts: _openAttempts);
    } catch (error) {
      AppLogger.instance.error('Could not open the database', error);
      throw app_error.DatabaseException(
        'Could not open the local database',
        details: '$error',
      );
    }
  }

  Future<Database> _openOnce() async {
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

/// Retries an open while the file reports itself locked.
///
/// sqflite answers a second open of the same file during a cold start with
/// SQLITE_BUSY; the first frame can ask for the database before the schema work
/// has finished, so the open waits and tries again instead of failing the app.
class DatabaseOpenRetry {
  const DatabaseOpenRetry._();

  /// A cold start can have two Dart entry points opening the same file: one
  /// runs the schema migration while the other waits. The budget is long enough
  /// for the migration to finish on a slow phone.
  static const int defaultAttempts = 20;

  static Future<T> run<T>(
    Future<T> Function() open, {
    int attempts = defaultAttempts,
    Duration Function(int attempt)? backoff,
  }) async {
    Object? lastError;
    for (int attempt = 1; attempt <= attempts; attempt++) {
      try {
        return await open();
      } catch (error) {
        lastError = error;
        if (!isBusy(error) || attempt == attempts) {
          rethrow;
        }
        AppLogger.instance.info('Database busy on open, retry $attempt');
        final int ms = (250 * attempt).clamp(250, 3000);
        final Duration wait = backoff?.call(attempt) ?? Duration(milliseconds: ms);
        await Future<void>.delayed(wait);
      }
    }
    throw lastError ?? StateError('database open failed');
  }

  static bool isBusy(Object error) {
    final String text = error.toString().toLowerCase();
    return text.contains('busy') || text.contains('locked');
  }
}
