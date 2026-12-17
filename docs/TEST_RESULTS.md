# Test Results

Environment: Linux container, Flutter 3.50.3 / Dart 3.14.3, JDK 17.0.13, 1 GB RAM.
Command: `flutter test` (52 tests across 10 files)

```
00:08 +52: All tests passed!
```

## What each suite proves

| File | Tests | Covers |
|---|---|---|
| `test/unit/playback_queue_test.dart` | 9 | next/previous bounds, repeat off/all/one, shuffle toggle, addNext insertion, removeAt index repair, jumpToMedia, replace |
| `test/unit/formatters_test.dart` | 4 | byte scaling, duration formats, speed/ETA, null handling |
| `test/unit/validators_test.dart` | 5 | http(s) only, loopback rejection, YouTube id parsing (watch/youtu.be/shorts/embed/bare), playlist ids, extension parsing |
| `test/unit/hls_manifest_test.dart` | 4 | master variants with resolution and bandwidth, segment counting, encryption detection, METHOD=NONE |
| `test/unit/download_task_test.dart` | 5 | progress clamping, indeterminate totals, ETA maths, database map round trip, status helpers |
| `test/unit/app_settings_test.dart` | 4 | defaults, key/value round trip, data-saver implies no thumbnails, bad values fall back |
| `test/unit/migrations_test.dart` | 4 | all ten tables created, schema version 3, media DAO round trip, settings DAO, migration ordering |
| `test/unit/localization_test.dart` | 4 | Arabic is RTL, English is LTR, sampled keys exist and differ in both languages, interpolation, unknown key fallback |
| `test/widget/media_widgets_test.dart` | 4 | MediaTile renders title/author/duration and fires onTap, no-thumbnail mode builds no Image, EmptyState renders body and action |
| `test/unit/download_engine_test.dart` | 7 | real HTTP download to disk (bytes + SHA-256 verified), Range resume from a partial file, server without Range restarts cleanly, failure path, duplicate detection, interrupted-task recovery, HLS segment download |
| `test/widget/app_boot_test.dart` | 2 | the real app graph boots: shell renders, Arabic is the default locale, Settings is reachable and shows its sections, providers are bound to a live database and start empty |
| **Total** | **52** | |

## Static analysis

`flutter analyze --no-fatal-infos --no-fatal-warnings` -> **0 errors**, 72 info/warning findings
(mostly `prefer_const_constructors` and the SDK's deprecation notice for `package:flutter/material.dart`
in favour of `material_ui`, which this Flutter version introduced).

## Not executed here, and why

| Check | Status |
|---|---|
| `flutter build apk --release` | Failed: OOM killer (1 GB container). See `KNOWN_LIMITATIONS.md` for the exact attempts and messages. |
| `flutter build windows --release` | Impossible on Linux; runs in CI on `windows-latest`. |
| Install and run on a physical Android device | Not available in this environment. |
| Play a real video/audio file end to end | Not available (no display, no media device). |
| Download a real file over HTTP | **Exercised**: `test/unit/download_engine_test.dart` runs a real `HttpServer` on loopback, downloads 256 KB, and verifies the bytes and SHA-256 on disk. |
| RTL layout on a device | Covered by unit tests of the localisation layer and by widget tests; visual check on hardware is pending. |

The honest summary: the source is verified by the analyzer and by 43 automated tests. The packaged
artifacts and on-device behaviour are not verified in this environment.
