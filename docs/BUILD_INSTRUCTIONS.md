# Joe Tube - Build Instructions

## Toolchain that was actually used to verify this source

| Tool | Version |
|---|---|
| Flutter | 3.50.3 (stable) |
| Dart | 3.14.3 |
| JDK | Temurin 17.0.13 |
| Android SDK | platform 36, build-tools 36.0.0, platform-tools 37.0.3 |
| Gradle | 9.5.0 (from the Flutter template) |

`flutter pub get`, `flutter analyze` and `flutter test` were executed with this toolchain:
analyze reports 0 errors, all 43 tests pass.

## Android

```bash
flutter pub get
flutter test
flutter build apk --release            # universal APK
flutter build appbundle --release      # for Google Play
```

Output: `build/app/outputs/flutter-apk/app-release.apk`.

### Signing for Google Play

1. Create a keystore:
   ```bash
   keytool -genkey -v -keystore ~/joetube-upload.jks -keyalg RSA -keysize 2048 \
           -validity 10000 -alias upload
   ```
2. Create `android/key.properties` (never commit it):
   ```
   storePassword=...
   keyPassword=...
   keyAlias=upload
   storeFile=/absolute/path/joetube-upload.jks
   ```
3. In `android/app/build.gradle.kts`, read those values and add a `signingConfigs.release` block,
   then set `buildTypes.release.signingConfig = signingConfigs.release`.
4. `flutter build appbundle --release`.

Without a keystore, `flutter build apk --release` still works: Flutter signs with the debug key,
which installs fine on a phone but is not accepted by Play.

### If Gradle is killed for memory

A release build needs roughly 3-4 GB of RAM for the Gradle/Kotlin/AGP JVM. On a small machine or a
1 GB container it is killed by the OOM killer (this is what happened in the environment where this
project was assembled - see `KNOWN_LIMITATIONS.md`). Use the CI workflow, or a machine with 8 GB.

## Windows 11 x64

Run on Windows only:

```powershell
flutter config --enable-windows-desktop
flutter pub get
flutter build windows --release
```

Output: `build\windows\x64\runner\Release\`. That folder is the portable app.

### Installer (EXE)

`.github/workflows/build.yml` runs Inno Setup on `windows-latest` and produces
`JoeTube-Windows-x64-Setup-v2.0.0.exe` with Start Menu and desktop shortcuts plus an uninstaller.

To build the installer locally: install [Inno Setup](https://jrsoftware.org/isinfo.php), then run
`ISCC.exe installer.iss` (the workflow contains the script).

## Optional: audio conversion on Windows

MP3, FLAC, WAV and OPUS conversion needs FFmpeg. Either put `ffmpeg.exe` next to `joetube.exe` or
add it to PATH. Without it, the Convert dialog reports that the engine is missing and offers only
the formats the platform can produce.

## Tests

```bash
flutter test                      # all tests
flutter test test/unit            # unit only
flutter test test/widget          # widget only
```

## CI

Push to `main` (or run the workflow manually). Artifacts:
- `JoeTube-Android` -> `JoeTube-Android-v2.0.0.apk`
- `JoeTube-Windows` -> `JoeTube-Windows-x64-Setup-v2.0.0.exe`
