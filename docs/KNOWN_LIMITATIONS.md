# Known Limitations

This file is deliberately blunt. It lists what is not done, and why.

## Build artifacts

1. **No APK was produced in the environment where this source was assembled.**
   The container has 1 GB of RAM. Gradle, the Android Gradle Plugin, Kotlin and the Dart frontend
   cannot fit in it:
   - with `-Xmx8G` (template default) the JVM is killed by the OOM killer (`dmesg`: "Out of memory:
     Killed process java ... anon-rss:856MB");
   - with `-Xmx1200m` and `-Xmx520m` the daemon dies the same way;
   - with `-Xmx384m -XX:MaxMetaspaceSize=192m` it dies of `OutOfMemoryError: Metaspace`;
   - raising metaspace to 700 MB and heap to 520 MB gets further (it reaches resource processing
     and Kotlin compilation) and is then killed again;
   - a debug build (no R8, no tree-shaking) is killed the same way, so this is not about the
     release optimiser.
   What *did* run in that environment: `flutter pub get`, `flutter analyze` (0 errors) and
   `flutter test` (the whole suite, all passing). The toolchain itself is proven; only the memory-hungry
   release build is not.
   **Where to get the APK:** `.github/workflows/build.yml` on GitHub's runners (4 GB+), or a local
   machine with 8 GB, per `docs/BUILD_INSTRUCTIONS.md`. `docs/BUILD_AR.md` walks through the GitHub
   route in Arabic, assuming no GitHub experience.

2. **No Windows EXE/MSI.** Building Windows binaries requires Windows. The workflow's
   `windows-latest` job produces `JoeTube-<version>-windows-setup.exe` with Inno Setup, and the
   release workflow publishes it as `windows-setup.exe` with its `.sha256`.

3. **The APK from CI is debug-signed** (Flutter's default when no keystore is configured). It
   installs on any phone and works fully, but Google Play will not accept it. Signing steps are in
   `docs/BUILD_INSTRUCTIONS.md`.

## Runtime

4. **YouTube refuses datacenter IPs.** Playback and download go through yt-dlp (`youtubedl-android`
   on the phone, the shipped binary on Windows). From a phone or a home connection that works.
   From a CI runner or any cloud address YouTube answers
   `Sign in to confirm you're not a bot. Use --cookies-from-browser or --cookies` for every video,
   while search still works from the same address. The app turns that into an Arabic panel with
   «افتحه في يوتيوب», «جرّب تاني» and «التفاصيل» in about six seconds instead of a spinner that
   never ends. No cookie file is requested, bundled or used.
5. **Search is real search now.** The Search tab queries YouTube through yt-dlp and shows the first
   four rows while the rest are still arriving. It used to filter the local library only, which
   looked like "search is broken" on a fresh install.

6. **Audio conversion is platform-dependent.**
   - Android: M4A/AAC only, by remuxing the existing AAC track (`MediaExtractor` + `MediaMuxer`).
     MP3, FLAC, WAV and OPUS need FFmpeg, which is not bundled (licence and size).
   - Windows/Linux: whatever FFmpeg on PATH (or next to the executable) can do. Without FFmpeg the
     Convert dialog reports the engine is missing instead of failing halfway.
   The UI only offers formats the platform reported as available.

7. **Equalizer is Android only.** Desktop audio has no equalizer in this build; the sliders are
   disabled and labelled rather than pretending.

8. **Picture-in-picture is Android only**, and depends on the device (API 26+).

9. **Desktop tray icon is not wired in this build.** The Windows runner creates the window; the tray
   service was removed because its plugin pulls a native hook that cannot compile on a Linux test
   machine without GTK/X11 headers. Re-adding it is a two-file change (documented in the developer
   guide) once a Windows build environment is available.

10. **Subtitles come from sidecar files** (`movie.srt` or `movie.vtt` next to the media). There is no
   subtitle search or download, and multiple audio tracks in a local file are not selectable
   (`video_player` exposes one track); YouTube's own player handles tracks for YouTube content.

11. **Multiple windows (Windows)** are not implemented. One window plus the mini player.

12. **Updates** are implemented and proven on Android: the app reads the newest GitHub release,
    downloads the APK, checks it against the release's own sha256 *and* against the app's signing
    certificate, then hands it to the system installer, which installs over the old build and keeps
    the data. Windows downloads and runs the published setup program the same way. Automatic checks
    are a setting and start switched off.

13. **Cloud sync is not implemented.** Backup and restore are local JSON files. Nothing is uploaded
    anywhere, which is also the privacy stance.

## Data and edge cases

14. **DASH support is narrow**: only single-file representations. Segmented DASH with separate
    audio/video tracks would need a muxing step that is not in this build.

15. **HLS output is a `.ts` file**, not remuxed to MP4. It plays in most players and inside Joe Tube,
    but it is not a clean `.mp4` container.

16. **Free-space reporting** uses `df` on desktop and `StatFs` on Android; on a platform where
    neither works the Storage screen shows `--` instead of a number.

17. **Fonts**: the brand kit specifies Montserrat (English) and Cairo (Arabic) but does not ship the
    font files. The app falls back to the platform font. Dropping the licensed TTFs into
    `assets/fonts/` and adding them to `pubspec.yaml` is the only change needed.

18. **Downloads from Instagram and TikTok are not proven.** The code path exists and YouTube-style
    extraction goes through the same yt-dlp engine, but no run has actually downloaded a file from
    either service, so it is listed here instead of claimed as working.

19. **Background audio, picture-in-picture, audio-only mode and playlists are built but not verified
    with evidence** (a screenshot or a recording). They are next on the verification list; nothing
    here says they work.

20. **The old player tab is gone.** It rendered a WebView, which the specification forbids. The one
    player surface is the app's own now-playing screen, driven by the same engine as the stream
    player.

21. **The screens were not exercised on a physical Android device or a Windows machine** in this
    environment. Widget tests cover rendering of the shared components, unit tests cover the logic
    and the database, but end-to-end playback and download on real hardware is untested here. That
    test pass belongs to whoever runs the build on real hardware.
