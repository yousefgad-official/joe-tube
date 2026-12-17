# Third-Party Libraries and Licences

Versions are the ones resolved by `pubspec.lock` in this release (Flutter 3.50.3 / Dart 3.14.3).
Licence identifiers were read from each package's own LICENSE file in the pub cache, not from memory.

## Direct dependencies

| Package | Version | Licence | Android | Windows | Purpose |
|---|---|---|---|---|---|
| provider | 6.1.6 | MIT | yes | yes | state management |
| sqflite | 2.4.7 | BSD-2-Clause | yes | no | SQLite on mobile |
| sqflite_common_ffi | 2.4.8 | BSD-2-Clause | no | yes | SQLite on desktop |
| sqlite3 | 3.9.3 | MIT | yes | yes | SQLite bindings; 3.x bundles the native library through its own build hook, so Windows needs no extra DLL step |
| path | 1.9.1 | BSD-3-Clause | yes | yes | path joins |
| path_provider | 2.1.6 | BSD-3-Clause | yes | yes | app data folders |
| shared_preferences | 2.5.6 | BSD-3-Clause | yes | yes | small preferences |
| video_player | 2.14.1 | BSD-3-Clause | yes | no (see note) | video surface |
| just_audio | 0.10.6 | MIT | yes | yes | audio engine |
| audio_session | 0.2.4 | MIT | yes | yes | audio focus |
| audio_service | 0.18.19 | MIT | yes | yes | media session types |
| just_audio_background | 0.0.1-beta.17 | MIT | yes | no | background audio + lock screen |
| file_picker | 13.6.3 | MIT | yes | yes | native file picker |
| url_launcher | 6.3.3 | BSD-3-Clause | yes | yes | opening the official player in a browser |
| webview_flutter | 4.14.1 | BSD-3-Clause | yes | no | embedded official YouTube player |
| crypto | 3.0.8 | BSD-3-Clause | yes | yes | SHA-256 |
| convert | 3.1.2 | BSD-3-Clause | yes | yes | streaming digest sink |
| intl | 0.20.3 | BSD-3-Clause | yes | yes | date/number formatting |
| flutter_secure_storage | 11.2.0 | BSD-3-Clause | yes | yes | YouTube API key |
| flutter_lints (dev) | 6.0.0 | BSD-3-Clause | - | - | lint rules |

Notes on platform support:
- `video_player` officially targets Android/iOS/macOS/web. On Windows the player falls back to the
  audio engine and the YouTube/browser path; video playback on Windows is therefore a known gap
  (`docs/KNOWN_LIMITATIONS.md`). Swap in `media_kit` if full Windows video is required.
- `webview_flutter` targets Android/iOS/macOS. On Windows, YouTube links open in the system browser
  in YouTube's own player, which keeps the official-playback rule intact.
- `just_audio_background` requires Android; on desktop it is initialised inside a try/catch and
  degrades to in-app playback.

## Transitive dependencies

`pubspec.lock` pins the full graph (135 packages). They are all BSD-3-Clause, BSD-2-Clause, MIT or
Apache-2.0; none is GPL/AGPL. The complete list with versions is in `pubspec.lock`.

## Assets

- JOE TUBE brand kit v1.0 (logos, app icons, Windows `.ico`, splash screens, colour tokens):
  supplied by the client, used under the client's own rights.
- Fonts: **not bundled**. The brand specifies Montserrat (English) and Cairo (Arabic), both SIL Open
  Font License 1.1. Add the TTFs to `assets/fonts/` if you want them; the app currently uses the
  platform font as the brand guide permits.

## Optional external binaries

- FFmpeg (audio conversion on Windows/Linux). Not bundled. If you ship it, comply with the licence of
  the build you ship: LGPL-2.1+ for a default build, GPL-2.0+ if GPL components are enabled.

## Full texts

Flutter's `showLicensePage` in the About screen renders every bundled package licence at runtime,
generated from the packages themselves. This file is the human-readable inventory; that page is the
authoritative text.
