# Privacy

## What Joe Tube does not do

- No account, no sign-in, no telemetry, no analytics, no crash reporting to a server.
- No upload of your library, history, favourites or files. Ever.
- No third-party advertising SDK.
- No background network traffic except when you ask for something: checking a link, downloading,
  or searching YouTube with your own API key.

## What is stored, and where

| Data | Where | Why |
|---|---|---|
| Library items, playlists, history, favourites, settings | local SQLite `joetube.db` | the app's own data |
| Downloaded files | the folder you choose | your media |
| Application log (last 500 lines in memory, daily file) | app data `logs/` | diagnosing your own problems |
| YouTube API key | platform secure storage (Keystore on Android, DPAPI on Windows) | YouTube search only |
| Backups | app data `backups/` or wherever you export | your choice |

Nothing above leaves the device unless you copy it there yourself.

## Network connections

| Trigger | Destination | Sent |
|---|---|---|
| Checking a pasted link | that link's host | a HEAD request (or a 1-byte ranged GET if HEAD is refused) |
| Downloading | that link's host | the download itself |
| YouTube search (only if you add a key) | `googleapis.com/youtube/v3` | your search words and your key |
| YouTube playback | `youtube.com` (embedded official player) | normal YouTube player traffic, under YouTube's own privacy terms |

## Private Mode

When enabled: playback progress is not written to history, and search terms are not stored. It does
not hide traffic from your network or your ISP, and it does not affect a download you start.

## Data Saver and No-Thumbnail mode

Both stop the app from requesting any image over the network. Rows show text only.

## Your controls

- Settings -> Privacy -> Private Mode.
- Settings -> Privacy -> Backup and restore (export a JSON file, restore it later).
- Settings -> Privacy -> reset every setting.
- Delete the app: Android removes app-private data; on Windows, uninstall and delete
  `%APPDATA%\com.joetube` if you want the database gone.
- Your media files are never deleted by uninstalling.

## Children and sensitive data

The app collects nothing, so there is nothing to expose. It does not require any permission beyond
network, notifications, media read and the playback foreground service.

## Contact

Privacy questions go to the client who commissioned this build.
