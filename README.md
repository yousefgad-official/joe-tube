# JOE TUBE v2.0

Video, audio and media management for Android and Windows 11, built with Flutter.

Joe Tube plays what you own or are allowed to keep: local files, direct media links,
HLS/DASH streams that publish their segments, and your own servers. YouTube links open in
YouTube's official player. Joe Tube does not extract YouTube streams, does not bypass ads,
DRM or access limits, and does not download content a source forbids.

## What is in this repository

| Area | Where |
|---|---|
| App code (Clean Architecture) | `lib/domain`, `lib/data`, `lib/presentation` |
| Database, migrations, DAOs | `lib/data/database` |
| Download engine and source providers | `lib/data/download`, `lib/data/media_providers` |
| Android native channels (PiP, notifications, storage, audio remux) | `android/app/src/main/kotlin/com/joetube/app/MainActivity.kt` |
| Windows runner | `windows/` |
| Tests | `test/unit`, `test/widget` |
| Documentation | `docs/` |
| CI that builds APK and Windows installer | `.github/workflows/build.yml` |

## Quick start

```bash
flutter pub get
flutter test          # 52 tests, all passing
flutter analyze       # 0 errors
flutter build apk --release
flutter build windows --release
```

Full steps, including signing, are in `docs/BUILD_INSTRUCTIONS.md`.
Non-technical build steps (GitHub Actions, no local setup) are in `docs/BUILD_AR.md`.

## Status of this build

- Source: complete, analyzed clean, tests passing.
- APK: **not built in this environment** (the build container has 1 GB of RAM and the Gradle
  JVM is killed by the OOM killer). Build it with the CI workflow or locally on a machine with
  at least 8 GB of RAM. Details and evidence: `docs/KNOWN_LIMITATIONS.md`.
- Windows installer: produced by the Windows job in the same workflow; it cannot be built on Linux.

## Documentation

- `docs/USER_GUIDE.md` - every screen and what it does
- `docs/INSTALLATION_GUIDE.md` - installing the APK and the Windows build
- `docs/DEVELOPER_GUIDE.md` - code map, conventions, how to add a source
- `docs/ARCHITECTURE.md` - layers, data flow, database schema
- `docs/BUILD_INSTRUCTIONS.md` - reproducible builds for both platforms
- `docs/BUILD_AR.md` - building through GitHub Actions, in Arabic
- `docs/DOWNLOAD_ENGINE.md` - the download engine in detail
- `docs/SUPPORTED_SOURCES.md` - what is supported, what is not, and why
- `docs/KNOWN_LIMITATIONS.md` - the honest list
- `docs/TEST_RESULTS.md` - what was actually executed
- `docs/CHANGELOG.md`
- `docs/PRIVACY.md`
- `THIRD_PARTY_LICENSES.md`
- `RELEASE_MANIFEST.md` - versions, sizes, SHA-256

## Licence

Proprietary, prepared for the client who commissioned it. Third-party components keep their own
licences, listed in `THIRD_PARTY_LICENSES.md`.
