# Changelog

## 2.0.0 - 2026-12-17

First consolidated build of JOE TUBE.

### Added
- Clean Architecture project: domain / data / presentation, composition root in `AppServices`.
- SQLite database with three append-only migrations and DAOs for every table in the specification.
- 13 screens: Home, Search, Explore, Player, Audio Center, Library, Downloads, Playlists, History,
  Favorites, Storage, Settings, About - all bound to real data.
- Universal download engine: streaming writes, HTTP range resume, per-task SHA-256, concurrency
  limit, speed cap, pause/cancel/retry, duplicate prevention, persisted queue, automatic folder
  organisation.
- Source providers: direct HTTP (video and audio), HLS (clear manifests), DASH (single-file
  representations), local files, YouTube (official playback only).
- Download dashboard with status, speed, size, date and per-row actions.
- Player: video and audio engines, queue, repeat/shuffle, auto-next, speed, sleep timer, mini
  player, brightness/volume, lock, subtitle sidecars, keyboard shortcuts, Android PiP.
- Audio Center: track table, transport, equalizer (Android), metadata editor, convert to audio.
- No-thumbnail and data-saver modes that never request an image.
- Arabic and English with full RTL/LTR switching; dark, light and system themes.
- Storage screen with real file accounting, duplicate detection by hash, cleanup.
- Backup and restore to a local JSON file; application log viewer.
- Android native channels: PiP, notifications, free space, M4A/AAC remux.
- Brand kit integration: launcher icons with adaptive layers, Windows icon, splash, token-based
  theme.
- GitHub Actions workflow building the Android APK and the Windows installer.
- Documentation set and third-party licence inventory.

### Known at release
- No APK or EXE was produced in the assembling environment (1 GB RAM; no Windows). See
  `docs/KNOWN_LIMITATIONS.md`.
