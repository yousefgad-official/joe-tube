# Release Manifest - JOE TUBE v2.0.0

| Field | Value |
|---|---|
| Product | JOE TUBE (Advanced Video, Audio & Media Management Platform) |
| Release name | JOE TUBE v2.0 - Universal Download Engine |
| Version | 2.0.0 |
| Build number | 200 |
| Build date | 2026-12-17 |
| Platforms targeted | Android (arm64, API 23+), Windows 11 x64 |
| Flutter / Dart | 3.50.3 / 3.14.3 |
| JDK | Temurin 17.0.13 |
| Android SDK | platform 36, build-tools 36.0.0 |
| Database schema | 3 |

## Deliverables in this package

| File | What it is | Status |
|---|---|---|
| `JoeTube-Complete-Source-v2.0.0.zip` | this source tree | complete |
| `JoeTube-Android-v2.0.0.apk` | Android release APK | **not produced** - see `docs/KNOWN_LIMITATIONS.md`; built by `.github/workflows/build.yml` or locally |
| `JoeTube-Windows-x64-Setup-v2.0.0.exe` | Windows installer | **not produced** - needs a Windows runner; built by the same workflow |

No placeholder or empty file stands in for a missing artifact.

## Verification actually performed

| Check | Command | Result |
|---|---|---|
| Dependencies resolve | `flutter pub get` | pass (135 packages) |
| Static analysis | `flutter analyze` | 0 errors, 72 info/warning |
| Unit + widget tests | `flutter test` | 52 passed, 0 failed |
| Android release build | `flutter build apk --release` | failed: OOM killer (~900 MB RSS cap). Debug build fails the same way. |
| Windows build | `flutter build windows --release` | not attempted: requires Windows |

## Integrity

`SHA256SUMS.txt` in the package root lists the SHA-256 of every file in this source tree
(`sha256sum -c SHA256SUMS.txt` verifies them). The SHA-256 of the ZIP itself is published next to
the ZIP as `JoeTube-Complete-Source-v2.0.0.zip.sha256`.

## Libraries

Every direct dependency with version, licence and platform support: `THIRD_PARTY_LICENSES.md`.
The full resolved graph: `pubspec.lock`.

## Documentation included

README, User Guide, Installation Guide, Developer Guide, Architecture, Build Instructions,
Build with GitHub Actions (Arabic), Download Engine, Supported Sources, Known Limitations,
Test Results, Changelog, Privacy, Third-Party Licences.
