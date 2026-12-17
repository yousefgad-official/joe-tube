# Joe Tube - Download Engine

## What it is

A queue that writes files to disk while they download, survives a restart, and refuses sources that
do not allow downloading. It is not a scraper: it downloads what a server publishes.

## Flow

```
link -> SourceResolver -> MediaSourceProvider.analyze()
      -> SourceAnalysis (formats the source really offers, or a reason it cannot)
      -> user picks a format
      -> DownloadTask (queued, persisted)
      -> DownloadEngine.pump() -> up to N concurrent tasks
      -> streaming write + SHA-256 + progress persisted every ~900 ms
      -> completed -> MediaImportService registers the file in the library
```

## Behaviours

| Requirement | Implementation |
|---|---|
| Quality discovery | Only what the response contains: one original format for a direct file, every variant for an HLS master, every single-file representation for DASH |
| Video or audio only | `MediaFormat.isAudioOnly`; audio-only jobs land in `Audio/<FORMAT>/` |
| Pause and resume | `Range: bytes=<n>-`; a server that answers 200 instead of 206 restarts the file rather than corrupting it |
| Resume after restart | Status is persisted; `recoverInterrupted()` turns `running`/`merging` back into `paused` on launch |
| Concurrency | 1-8, default 3, applied live from Settings |
| Speed cap | Token window per chunk; sleeping the sink when the window budget is spent |
| Progress, speed, ETA | Persisted bytes plus an exponential-free sliding window per task |
| Integrity | SHA-256 computed on the bytes as they are written; stored on the task |
| Duplicate prevention | `existsCompletedForUrl()` before a task is created |
| Failure handling | Typed error text on the task, retry with attempt counter, notification |
| Storage safety | Partial files stay in place; a failed job can be resumed or removed without touching other files |

## HLS

A clear playlist is downloaded segment by segment and concatenated into a `.ts` file. A playlist
that declares `#EXT-X-KEY:METHOD=AES-128` (or any non-NONE method) is reported as protected and is
never fetched - Joe Tube does not decrypt streams.

## DASH

Only representations that point at a single file are offered. A manifest containing
`ContentProtection` (DRM) is reported as not downloadable.

## Files on disk

```
<download folder>/
  Videos/HD/  Videos/Full_HD/  Videos/2K/  Videos/4K/  Videos/8K/
  Audio/MP3/  Audio/M4A/  Audio/FLAC/  Audio/AAC/  Audio/WAV/  Audio/OPUS/
  Playlists/<playlist name>/
```

Names are sanitised; a duplicate name gets ` (1)`, ` (2)` when auto-rename is on.

## Error messages the user sees

| Situation | Message |
|---|---|
| Not a link | "That link is not a valid http(s) address" |
| Unknown source | "This source is not supported" |
| Source forbids download | "Download not permitted" plus the reason |
| YouTube link | "Download not available for this source" plus a button to the official player |
| Network failure | "Network error: ..." |
| Disk problem | "File error: ..." |

## Limits worth knowing

- No DRM, no encrypted HLS, no authentication flows, no paywalled sources.
- A server that requires cookies or a signed URL works only if the URL you paste is already signed.
- YouTube is playback only. There is no extraction path in this codebase, by design.
