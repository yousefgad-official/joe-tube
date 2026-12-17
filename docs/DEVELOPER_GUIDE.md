# Joe Tube - Developer Guide

## Getting productive in ten minutes

```bash
flutter pub get
flutter test            # 43 tests, ~6 s
flutter analyze
flutter run -d windows  # or a connected Android device
```

## Code map

| I need to change... | Go to |
|---|---|
| a screen | `lib/presentation/screens/<area>/` |
| shared widget | `lib/presentation/widgets/` |
| app state | `lib/presentation/providers/` |
| SQL or a table | `lib/data/database/` (dao + migrations) |
| a repository | `lib/data/repositories/` and the contract in `lib/domain/repositories/` |
| download behaviour | `lib/data/download/download_engine.dart` |
| link inspection | `lib/data/media_providers/` |
| theme colours | `lib/core/theme/app_colors.dart` (from the brand tokens) |
| any user-visible string | `lib/core/localization/app_localizations.dart` (both maps) |
| Android native | `android/app/src/main/kotlin/com/joetube/app/MainActivity.kt` |

## Conventions

- Immutable entities with `copyWith`; no `==` overrides except where identity matters.
- Repositories return domain entities, never raw maps.
- Providers expose read-only views (`List.unmodifiable`) and `Future<void>` mutators.
- Every user-visible string goes through `l10n.t('key')`; add the key to both maps in the same
  commit. `test/unit/localization_test.dart` fails if a key used by the test list is missing.
- No `print`; use `AppLogger.instance`.
- No silent `catch`: log with context, or convert to an `AppException` and surface it.

## Adding a media source

1. Create `lib/data/media_providers/my_provider.dart`:

```dart
class MyProvider implements MediaSourceProvider {
  @override String get id => 'my_source';
  @override String get name => 'My source';
  @override int get priority => 50;           // lower runs first
  @override bool get supportsDownload => true;

  @override
  bool canHandle(Uri uri) => uri.host.endsWith('mysite.test');

  @override
  Future<SourceAnalysis> analyze(String url) async {
    // Inspect the source, return ONLY formats it really offers.
    // If it does not allow downloads, set isDownloadPermitted: false
    // and a messageKey the UI can show.
  }
}
```

2. Add it to the list in `SourceResolver`.
3. Add a unit test that feeds a recorded response and asserts the parsed formats.

Rules: never report a format you did not see; never bypass protection or a paywall; when the source
does not permit downloading, say so through `isDownloadPermitted` instead of failing later.

## Adding a setting

1. Add the field to `AppSettings` (and to `toMap`/`fromMap`, `copyWith`).
2. Add a setter to `SettingsProvider`.
3. Add a control in `SettingsScreen` with a new key in both localization maps.

`app_settings` is key/value, so no migration is needed.

## Adding a screen

1. Create the file under `lib/presentation/screens/<area>/`.
2. Add a destination in `lib/presentation/shell/app_shell.dart` (`_destinations` + `_screen`).
3. If it needs data, add a method to an existing provider rather than a new one where possible.

## Tests

- `test/unit` - pure logic and the database (in-memory via `sqflite_common_ffi`).
- `test/widget` - rendering and interaction without a device.

Run `flutter test --coverage` for coverage; the report is written to `coverage/lcov.info`.

## Native channels

| Channel | Methods | Used by |
|---|---|---|
| `joetube/pip` | `enter` | Player, picture-in-picture |
| `joetube/notifications` | `show` | Download finished/failed |
| `joetube/storage` | `freeBytes` | Storage screen |
| `joetube/audio_extract` | `capabilities`, `extractAudio` | Convert to audio |

Every Dart call site catches `MissingPluginException` and degrades, so the app still runs on a
platform where a channel is not implemented.

## Debugging

- Settings -> Privacy -> Application log shows the last 120 lines.
- On Windows the log file is in `%APPDATA%\com.joetube\joetube\logs\`.
- `flutter run --profile` for realistic playback performance.
