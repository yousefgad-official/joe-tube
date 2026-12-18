import 'package:sqflite/sqflite.dart';

import 'data/audio/audio_extractor.dart';
import 'data/database/app_database.dart';
import 'data/download/download_engine.dart';
import 'data/media/media_import_service.dart';
import 'data/media_providers/source_resolver.dart';
import 'data/platform/app_paths.dart';
import 'data/platform/network_status.dart';
import 'data/platform/disk_info.dart';
import 'data/platform/download_notifications.dart';
import 'data/platform/notification_service.dart';
import 'data/platform/share_service.dart';
import 'data/platform/storage_permission_service.dart';
import 'data/repositories/file_storage_repository.dart';
import 'data/repositories/json_backup_repository.dart';
import 'data/repositories/sqlite_download_repository.dart';
import 'data/repositories/sqlite_library_repository.dart';
import 'data/repositories/sqlite_local_media_repository.dart';
import 'data/repositories/sqlite_media_repository.dart';
import 'data/repositories/sqlite_playlist_repository.dart';
import 'data/repositories/sqlite_settings_repository.dart';
import 'data/repositories/sqlite_vault_repository.dart';
import 'data/youtube/youtube_playback.dart';
import 'data/ytdlp/ytdlp_service.dart';
import 'domain/repositories/backup_repository.dart';
import 'domain/repositories/download_repository.dart';
import 'domain/repositories/library_repository.dart';
import 'domain/repositories/local_media_repository.dart';
import 'domain/repositories/media_repository.dart';
import 'domain/repositories/playlist_repository.dart';
import 'domain/repositories/settings_repository.dart';
import 'domain/repositories/storage_repository.dart';

/// Composition root. Everything below the UI is created once here and handed to
/// the providers, so tests can build the same graph with an in-memory database.
class AppServices {
  AppServices({
    AppDatabase? database,
    AppPaths? paths,
    MediaRepository? mediaRepository,
    PlaylistRepository? playlistRepository,
    DownloadRepository? downloadRepository,
    LibraryRepository? libraryRepository,
    LocalMediaRepository? localMediaRepository,
    SqliteVaultRepository? vaultRepository,
    SettingsRepository? settingsRepository,
    StorageRepository? storageRepository,
    BackupRepository? backupRepository,
    DownloadEngine? downloadEngine,
    MediaImportService? importService,
    SourceResolver? sourceResolver,
    AudioExtractor? audioExtractor,
    NotificationService? notificationService,
    StoragePermissionService? storagePermissionService,
    DownloadNotifications? downloadNotifications,
    DiskInfo? diskInfo,
    YoutubePlayback? youtubePlayback,
    ShareService? share,
  }) {
    this.database = database ?? AppDatabase.instance;
    this.paths = paths ?? AppPaths();
    this.mediaRepository = mediaRepository ?? SqliteMediaRepository(this.database);
    this.playlistRepository = playlistRepository ?? SqlitePlaylistRepository(this.database);
    this.downloadRepository = downloadRepository ?? SqliteDownloadRepository(this.database);
    this.libraryRepository = libraryRepository ?? SqliteLibraryRepository(this.database);
    this.localMediaRepository = localMediaRepository ?? SqliteLocalMediaRepository(this.database);
    this.vaultRepository = vaultRepository ?? SqliteVaultRepository(this.database);
    this.settingsRepository = settingsRepository ?? SqliteSettingsRepository(this.database);
    this.notificationService = notificationService ?? NotificationService();
    this.storagePermissionService = storagePermissionService ?? StoragePermissionService();
    this.downloadNotifications = downloadNotifications ?? DownloadNotifications();
    this.diskInfo = diskInfo ?? DiskInfo();
    this.storageRepository = storageRepository ??
        FileStorageRepository(
          this.paths,
          diskFreeProvider: this.diskInfo.freeBytes,
          onFileDeleted: (String path) async {
            // Every table that remembers a file path has to forget the file the
            // cleaner deleted, not just the library row.
            await this.mediaRepository.deleteWhereLocalPath(path);
            final Database db = await this.database.database;
            await db.delete('download_tasks', where: 'file_path = ?', whereArgs: <Object?>[path]);
            await db.delete('local_files', where: 'path = ?', whereArgs: <Object?>[path]);
          },
        );
    this.backupRepository = backupRepository ??
        JsonBackupRepository(
          media: this.mediaRepository,
          playlists: this.playlistRepository,
          library: this.libraryRepository,
          settings: this.settingsRepository,
          localMedia: this.localMediaRepository,
          paths: this.paths,
        );
    this.importService = importService ??
        MediaImportService(
          mediaRepository: this.mediaRepository,
          localMediaRepository: this.localMediaRepository,
        );
    this.sourceResolver = sourceResolver ?? SourceResolver();
    this.audioExtractor = audioExtractor ?? AudioExtractor.create();
    this.youtubePlayback = youtubePlayback ?? const YoutubePlayback();
    this.share = share ?? ShareService();
    this.downloadEngine = downloadEngine ??
        DownloadEngine(
          isMetered: const NetworkStatus().isMetered,
          repository: this.downloadRepository,
          paths: this.paths,
          onCompleted: this.importService.registerDownload,
          ytdlpDownload: (String url, String directory, {bool audioOnly = false, bool playlist = false}) async {
            // YouTube only lets a download through when the request carries the
            // browser's session, so the cookie file is refreshed first.
            final String host = Uri.tryParse(url)?.host ?? '';
            if (host.endsWith('youtube.com') || host.endsWith('youtu.be')) {
              await ytdlp.syncCookies();
            }
            final YtdlpDownloadResult result =
                await ytdlp.download(url, directory, audioOnly: audioOnly, playlist: playlist);
            return YtdlpRunResult(
              exitCode: result.exitCode,
              path: result.path,
              output: result.output,
              error: result.error,
            );
          },
        );
  }

  /// One yt-dlp bridge for the whole app: the native side runs a single
  /// background thread, so every caller shares the same instance.
  final YtdlpService ytdlp = YtdlpService();

  late final AppDatabase database;
  late final AppPaths paths;
  late final MediaRepository mediaRepository;
  late final PlaylistRepository playlistRepository;
  late final DownloadRepository downloadRepository;
  late final LibraryRepository libraryRepository;
  late final LocalMediaRepository localMediaRepository;
  late final SqliteVaultRepository vaultRepository;
  late final SettingsRepository settingsRepository;
  late final StorageRepository storageRepository;
  late final BackupRepository backupRepository;
  late final DownloadEngine downloadEngine;
  late final MediaImportService importService;
  late final SourceResolver sourceResolver;
  late final AudioExtractor audioExtractor;
  late final NotificationService notificationService;
  late final StoragePermissionService storagePermissionService;
  late final DownloadNotifications downloadNotifications;
  late final DiskInfo diskInfo;
  late final YoutubePlayback youtubePlayback;
  late final ShareService share;

  Future<void> initialize() async {
    await database.init();
    await downloadEngine.initialize();
  }
}
