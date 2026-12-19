import 'package:sqflite_common/sqlite_api.dart';

/// One schema step. Migrations are append-only: never edit a shipped step,
/// add a new one and bump the database version in AppConstants.
abstract class Migration {
  const Migration();

  int get version;

  Future<void> up(DatabaseExecutor db);
}

class MigrationV1 extends Migration {
  const MigrationV1();

  @override
  int get version => 1;

  @override
  Future<void> up(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE media_items (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        kind TEXT NOT NULL,
        source_type TEXT NOT NULL,
        source_id TEXT NOT NULL,
        author TEXT,
        description TEXT,
        thumbnail_url TEXT,
        duration_ms INTEGER,
        published_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        mime_type TEXT,
        size_bytes INTEGER,
        is_downloadable INTEGER NOT NULL DEFAULT 0,
        local_path TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE playlists (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT,
        is_smart INTEGER NOT NULL DEFAULT 0,
        smart_query TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE playlist_items (
        id TEXT PRIMARY KEY,
        playlist_id TEXT NOT NULL,
        media_id TEXT NOT NULL,
        position INTEGER NOT NULL,
        added_at TEXT NOT NULL,
        FOREIGN KEY (playlist_id) REFERENCES playlists (id) ON DELETE CASCADE,
        FOREIGN KEY (media_id) REFERENCES media_items (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE download_tasks (
        id TEXT PRIMARY KEY,
        url TEXT NOT NULL,
        title TEXT NOT NULL,
        status TEXT NOT NULL,
        container TEXT NOT NULL,
        media_id TEXT,
        format_id TEXT,
        quality_label TEXT,
        file_path TEXT,
        bytes_downloaded INTEGER NOT NULL DEFAULT 0,
        total_bytes INTEGER,
        error_message TEXT,
        priority INTEGER NOT NULL DEFAULT 0,
        retries INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        completed_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE watch_history (
        id TEXT PRIMARY KEY,
        media_id TEXT NOT NULL UNIQUE,
        position_ms INTEGER NOT NULL DEFAULT 0,
        duration_ms INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (media_id) REFERENCES media_items (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE favorites (
        media_id TEXT PRIMARY KEY,
        added_at TEXT NOT NULL,
        FOREIGN KEY (media_id) REFERENCES media_items (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE search_history (
        id TEXT PRIMARY KEY,
        query TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }
}

class MigrationV2 extends Migration {
  const MigrationV2();

  @override
  int get version => 2;

  @override
  Future<void> up(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE local_files (
        id TEXT PRIMARY KEY,
        media_id TEXT,
        path TEXT NOT NULL UNIQUE,
        size_bytes INTEGER NOT NULL DEFAULT 0,
        mime_type TEXT NOT NULL DEFAULT 'application/octet-stream',
        added_at TEXT NOT NULL,
        checksum TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE audio_metadata (
        media_id TEXT PRIMARY KEY,
        title TEXT,
        artist TEXT,
        album TEXT,
        cover_path TEXT,
        bitrate_kbps INTEGER,
        sample_rate INTEGER,
        channels INTEGER,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (media_id) REFERENCES media_items (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX idx_media_kind ON media_items (kind)');
    await db.execute('CREATE INDEX idx_media_updated ON media_items (updated_at DESC)');
    await db.execute('CREATE INDEX idx_playlist_items_playlist ON playlist_items (playlist_id, position)');
    await db.execute('CREATE INDEX idx_download_status ON download_tasks (status)');
  }
}

class MigrationV3 extends Migration {
  const MigrationV3();

  @override
  int get version => 3;

  @override
  Future<void> up(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE download_tasks ADD COLUMN supports_resume INTEGER NOT NULL DEFAULT 0');
    await db.execute('ALTER TABLE download_tasks ADD COLUMN etag TEXT');
    await db.execute('ALTER TABLE download_tasks ADD COLUMN checksum TEXT');
    await db.execute('ALTER TABLE download_tasks ADD COLUMN is_audio_only INTEGER NOT NULL DEFAULT 0');
    await db.execute('ALTER TABLE download_tasks ADD COLUMN provider_id TEXT');
    await db.execute('ALTER TABLE download_tasks ADD COLUMN source_label TEXT');
    await db.execute('CREATE INDEX idx_history_updated ON watch_history (updated_at DESC)');
    await db.execute('CREATE INDEX idx_media_title ON media_items (title)');
  }
}

/// The vault: files the user locked away. They stay on the phone, they are just
/// kept out of the playback tab and out of every list until the vault is opened.
class MigrationV4 extends Migration {
  const MigrationV4();

  @override
  int get version => 4;

  @override
  Future<void> up(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE vault_files (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        file_path TEXT NOT NULL,
        is_audio INTEGER NOT NULL DEFAULT 0,
        size_bytes INTEGER NOT NULL DEFAULT 0,
        added_at TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_vault_added ON vault_files (added_at DESC)');
  }
}

/// The vault moves a locked file into the app's own storage. The original path
/// is kept so unlocking puts it back where the user had it.
class MigrationV5 extends Migration {
  const MigrationV5();

  @override
  int get version => 5;

  @override
  Future<void> up(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE vault_files ADD COLUMN original_path TEXT');
  }
}

/// The poster of a download, so My Files can show a thumbnail instead of a
/// generic icon. Additive: an older row simply has no poster.
class MigrationV6 extends Migration {
  const MigrationV6();

  @override
  int get version => 6;

  @override
  Future<void> up(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE download_tasks ADD COLUMN thumbnail_url TEXT');
  }
}

/// Where a finished download is published, so the phone's own file manager can
/// open it: a MediaStore URI on Android, a Downloads path on desktop.
class MigrationV7 extends Migration {
  const MigrationV7();

  @override
  int get version => 7;

  @override
  Future<void> up(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE download_tasks ADD COLUMN public_path TEXT');
  }
}

/// Ordered list of every migration the app knows about.
const List<Migration> allMigrations = <Migration>[
  MigrationV1(),
  MigrationV2(),
  MigrationV3(),
  MigrationV4(),
  MigrationV5(),
  MigrationV6(),
  MigrationV7(),
];

/// Applies migrations between [fromVersion] and [toVersion] inclusive.
class MigrationRunner {
  const MigrationRunner(this.migrations);

  final List<Migration> migrations;

  int get latestVersion => migrations.isEmpty
      ? 0
      : migrations.map((Migration m) => m.version).reduce((int a, int b) => a > b ? a : b);

  Future<void> run(DatabaseExecutor db, int fromVersion, int toVersion) async {
    final List<Migration> ordered = List<Migration>.from(migrations)
      ..sort((Migration a, Migration b) => a.version.compareTo(b.version));
    for (final Migration migration in ordered) {
      if (migration.version > fromVersion && migration.version <= toVersion) {
        await migration.up(db);
      }
    }
  }
}
