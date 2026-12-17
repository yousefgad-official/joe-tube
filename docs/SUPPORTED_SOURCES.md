# Supported Sources

## Supported for download

| Source | Detection | What is offered | Notes |
|---|---|---|---|
| Direct file URL (mp4, webm, mkv, mov) | `http(s)` with a video content type or a known extension | The original file, with size and bitrate when the server reports them | Resume when the server supports `Range` |
| Direct audio URL (mp3, m4a, aac, wav, flac, opus, ogg) | `http(s)` with an audio content type | The original file | Saved under `Audio/<FORMAT>/` |
| HLS (`.m3u8`) | URL path ends in `.m3u8` | Every variant in the master playlist (resolution, bandwidth) | Clear manifests only; encrypted manifests are refused |
| DASH (`.mpd`) | URL path ends in `.mpd` | Single-file representations (resolution, bandwidth, codecs) | Manifests with `ContentProtection` are refused |
| Your own server / NAS | Same as direct file | Same as direct file | Private addresses on the local network work if reachable |
| Local files | File picker | Imported into the library, no download needed | Convert to audio where an engine exists |

## Playback only (no download)

| Source | Behaviour |
|---|---|
| YouTube video or playlist link | Recognised by the YouTube provider, opened in YouTube's official player (embedded IFrame player on Android, system browser on Windows). The UI states that download is unavailable and explains why. |

## Explicitly not supported

- Extracting YouTube stream URLs, signatures or manifests.
- Bypassing ads, DRM (`ContentProtection`), paywalls or geo-blocks.
- Decrypting AES-128 HLS.
- Downloading from sites whose terms forbid it.
- Any form of authentication scraping, cookie reuse or logged-in session extraction.

These are not missing features; they are the boundary the app is built around.

## Adding a source

See `docs/DEVELOPER_GUIDE.md` -> "Adding a media source". A provider must report only formats it can
see in the response, and must set `isDownloadPermitted: false` with a reason when the source does
not allow downloading.
