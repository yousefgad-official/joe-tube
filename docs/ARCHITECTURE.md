# Joe Tube - Architecture

## Layers

```
lib/
  domain/            pure Dart: entities, repository contracts, playback queue
  data/              SQLite, DAOs, repository implementations, providers, engine
  presentation/      providers (ChangeNotifier) and screens/widgets
  core/              theme, localization, formatters, validators, logger, errors
  app_services.dart  composition root
  app.dart           provider graph + MaterialApp
  main.dart          platform init (background audio, logging, desktop window)
```

Rules the code follows:
- `domain` imports nothing from `data` or `presentation`. It has no Flutter dependency except
  `dart:ui` types it does not use.
- `data` implements `domain` contracts. Only `data` touches `dart:io`, `sqflite` or HTTP.
- `presentation` talks to `domain` contracts through providers; it never builds SQL.
- Widgets never call repositories directly; they read a provider.

## Dependency direction

```
Screen/Widget  ->  Provider (ChangeNotifier)  ->  Repository contract  ->  Repository impl  ->  DAO  ->  SQLite
                                                   SourceResolver      ->  MediaSourceProvider (HTTP)
                                                   DownloadEngine      ->  file system + HTTP
```

`AppServices` builds the graph once. Tests build the same graph with `sqflite_common_ffi` and an
in-memory database (`test/unit/migrations_test.dart`).

## Database

Schema version 3, migrations are append-only (`lib/data/database/migrations/migrations.dart`).

| Version | Change |
|---|---|
| 1 | media_items, playlists, playlist_items, download_tasks, watch_history, favorites, search_history, app_settings |
| 2 | local_files, audio_metadata, indexes for kind/updated/playlist/status |
| 3 | download_tasks.supports_resume, etag, checksum, is_audio_only, provider_id, source_label; history and title indexes |

Tables the specification asked for, and where they are:

| Spec table | Implementation |
|---|---|
| MediaItems | `media_items` |
| Playlists | `playlists` |
| PlaylistItems | `playlist_items` (FK cascade) |
| DownloadTasks | `download_tasks` |
| WatchHistory | `watch_history` (one row per media, UNIQUE) |
| Favorites | `favorites` |
| SearchHistory | `search_history` (trimmed to 30 rows) |
| AppSettings | `app_settings` (key/value, so new settings need no migration) |
| LocalFiles | `local_files` (UNIQUE path) |
| AudioMetadata | `audio_metadata` |

`PRAGMA foreign_keys = ON` is set on open. On Android the sqflite plugin factory is used; on
Windows/Linux/macOS the FFI factory is used, so the same SQL runs everywhere.

## Playback

`PlayerProvider` owns both engines:
- video: `video_player` (file or network URL), with subtitle sidecar discovery (`.srt`/`.vtt`).
- audio: `just_audio`, with `just_audio_background` for the Android media session, lock-screen
  controls and background playback. Each audio source carries an `audio_service` `MediaItem` tag,
  which the background service requires.
- queue, repeat, shuffle and auto-next live in `domain/playback_queue.dart` - pure logic, unit
  tested without a device.
- progress is written every five seconds and on pause; Private Mode skips the write.

## Downloads

`DownloadEngine` is a queue over `DownloadRepository` with:
- streaming writes (`IOSink`), never a full file in memory,
- HTTP `Range` resume when the server answers 206,
- per-task SHA-256 computed while writing,
- concurrency limit, speed cap, pause/cancel flags checked per chunk,
- HLS segment-by-segment download when the playlist is clear,
- persisted status so a restart resumes what the server allows.

Full detail: `docs/DOWNLOAD_ENGINE.md`.

## Sources

`SourceResolver` picks the first `MediaSourceProvider` that matches, ordered by priority:
local file (0), YouTube (1), HLS (10), DASH (11), direct HTTP (100). A YouTube link therefore can
never fall through to the direct downloader.

Adding a source means one new class implementing `MediaSourceProvider` and one line in the resolver
list. Nothing else changes.

## Theme

Colours come from the brand kit's `design-tokens.css` (`lib/core/theme/app_colors.dart`), and both
themes are built from one function so light and dark cannot drift. Orange is reserved for primary
actions, active navigation, progress and selection.

## Localization

`AppLocalizations` holds two complete maps (Arabic, English) and a `t()` lookup plus `n()` for
interpolation. No code generation, no build step, and a unit test asserts that the keys used by the
UI resolve in both languages.

## Error handling

Failures are typed (`core/errors/app_exception.dart`) and every layer logs through `AppLogger`,
which keeps a 500-line ring buffer, writes a daily file, and feeds the log viewer in Settings.
Downloads and playback never crash on a notification or log failure.
