# JOE TUBE — build status

Canonical source: /downloads/joetube

## Done
- 97 Dart files, Clean Architecture, 13 screens, all bound to SQLite data.
- `flutter pub get` OK; `flutter analyze` 0 errors; `flutter test` 43/43 pass.
- Docs set (13 files), THIRD_PARTY_LICENSES, RELEASE_MANIFEST, SHA256SUMS (201 files).
- GitHub Actions workflow builds APK + Windows installer; Arabic guide in docs/BUILD_AR.md.

## Not done here, and why
- APK: Gradle JVM OOM-killed by the 1 GB container at every heap/metaspace setting tried.
- Windows EXE: needs Windows; produced by the workflow.
- No on-device run: no Android device or display in this environment.

Next: run the workflow (or a machine with 8 GB RAM) to produce both artifacts; then on-device
smoke test of playback, download and RTL.
