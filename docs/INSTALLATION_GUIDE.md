# Joe Tube - Installation Guide

## Android

**Requirements:** Android 6.0 (API 23) or newer, 64-bit device recommended, ~30 MB free plus space
for your media.

1. Get `JoeTube-Android-v2.0.0.apk` (from the CI artifact, or build it yourself).
2. Copy it to the phone (USB, Drive, Telegram, anything).
3. Open it from the file manager. Android asks to allow installs from that app the first time:
   **Settings -> Apps -> Special access -> Install unknown apps -> allow for your file manager or
   browser**.
4. Install, then open **Joe Tube**.

Permissions the app asks for and why:
- Internet: downloading and YouTube search.
- Notifications: download finished / failed.
- Media read (Android 13+ granular): importing your own files.
- Foreground service (media playback): keeps audio playing with the screen off.

Nothing else is requested. There is no account, no login, no analytics.

## Windows 11 x64

**Requirements:** Windows 11 x64 (Windows 10 21H2+ also works), ~80 MB disk.

1. Run `JoeTube-Windows-x64-Setup-v2.0.0.exe`.
2. Windows SmartScreen will warn that the publisher is unknown, because the installer is not
   signed with a commercial certificate. **More info -> Run anyway**.
3. The installer creates Start Menu and desktop shortcuts and registers an uninstaller in
   **Settings -> Apps -> Installed apps -> Joe Tube**.

Portable alternative: the CI job also leaves the raw `Release` folder in the build output; you can
copy that folder anywhere and run `joetube.exe` without installing.

## First-run checklist

1. Settings -> Downloads -> pick a download folder (default is inside the app data folder).
2. Settings -> Privacy -> paste your own YouTube Data API v3 key if you want YouTube search.
3. Import a few local files from Home or Library to confirm playback works on your device.

## Uninstall

- Android: long press the icon -> Uninstall. Downloaded files stay where you saved them.
- Windows: Settings -> Apps -> Joe Tube -> Uninstall. Your media files are not touched.

## Where data lives

- Android: app-private storage (`/data/data/com.joetube.app`), database `joetube.db`.
- Windows: `%APPDATA%\com.joetube\joetube\` with `joetube.db`, `logs/`, `backups/`.
- Downloads go to the folder you choose in Settings, organised into `Videos/HD`, `Videos/Full_HD`,
  `Videos/4K`, `Audio/MP3` and so on unless you turn organisation off.
