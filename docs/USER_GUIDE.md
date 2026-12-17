# Joe Tube - User Guide

## First run

1. The app opens on **Home**. The theme follows Settings; dark is the default, Arabic is the
   default language.
2. Two ways to get content in:
   - **Import local files** picks video or audio from the device.
   - **Download from a link** opens the Downloads screen with the link box ready.

## The 13 screens

### 1. Home
Continue watching (anything you started and did not finish), recently added items, and shortcuts
to import files or paste a link. Tapping an item plays it and opens the Player.

### 2. Search
Searches your library by title, channel or description. Recent searches are kept unless Private
Mode is on. If you add a YouTube Data API key in Settings, YouTube search becomes available
through Google's official API; without a key the screen says so and searches only local media.

### 3. Explore
Browse by kind (video or audio) and by source, plus a short explanation of how YouTube playback
works and a button that opens the official player.

### 4. Player
- Tap the surface to show or hide controls.
- Double tap seeks forward 10 seconds; the slider seeks anywhere.
- Controls: previous / play-pause / next, speed (0.5x to 3x), sleep timer, queue, lock, subtitles
  indicator, volume, brightness.
- Keyboard (Windows): Space play/pause, Left/Right seek, F fullscreen, Esc back.
- Picture-in-picture on Android when the device supports it.
- YouTube links render the official YouTube player. There is no download button for them, on
  purpose; the screen states why.
- Playback position is saved every five seconds, so Continue watching picks up where you stopped.
  In Private Mode nothing is written to history.

### 5. Audio Center
A track table with title, source and duration, a transport bar with shuffle, repeat (off / all /
one), equalizer, sleep timer and "convert to audio". Tapping the pencil edits the title, artist and
album stored in the database.

Convert to audio: pick a local video, a format and (for lossy formats) a bitrate. Android remuxes
the existing AAC track to M4A without re-encoding; MP3, FLAC, WAV and OPUS need FFmpeg, which the
app looks for next to the executable or on PATH. When no engine is available the dialog says so
instead of offering a button that would fail.

Equalizer: five bands (60, 230, 910, 3600, 14000 Hz) on Android. On desktop the sliders are
disabled and labelled, because this build has no desktop equalizer.

### 6. Library
Filter by All / Videos / Audio, sort by recent, title or duration, and choose a view: grid, list,
compact or minimal. The eye button hides all thumbnails: in that mode no image request is made at
all (also true for Data Saver). Swipe an item left to remove it from the library; the file itself
is not deleted.

### 7. Downloads
The link box is the entry point for everything downloadable:
1. Paste or type a link (the paste button reads the clipboard), press **Check link**.
2. Joe Tube inspects the source and lists only the formats it really found: resolution, container,
   bitrate, size when the server reports it.
3. Choose **Video** or **Audio only**, pick a format, and the job enters the queue.

The dashboard shows active, completed and failed counts, total downloaded size and current speed.
Each row shows name, quality, size, status, speed and date, with pause, resume, cancel, retry and
remove. Concurrency (1-8) and a speed cap are adjustable right there.

If a source does not allow downloading, or the link is a YouTube link, the screen says so and
offers to open the official player instead. Nothing is queued.

### 8. Playlists
Create normal or smart playlists. A smart playlist is filled by a rule such as
`duration>20m && kind:video`. Inside a playlist you can remove items and run duplicate detection,
which removes repeated entries (it never deletes files).

### 9. History
Everything you played, with position and progress. Resume from the row, remove one entry, or clear
everything.

### 10. Favorites
Items you marked with the heart, from any screen.

### 11. Storage
Real file-system accounting of the download folder: video, audio, other and temporary files, free
space where the platform can report it, the ten largest files, and duplicate detection by content
hash. Two buttons: clean temporary files, delete duplicates (keeps the first of each group).

### 12. Settings
Appearance (theme dark/light/system, language Arabic/English, hide thumbnails, data saver),
playback (auto play next, default speed), downloads (folder, concurrency, speed cap, Wi-Fi only,
always ask quality, auto rename, skip duplicates, organise folders, notifications), privacy
(private mode, YouTube API key, backup and restore, application log), and reset.

### 13. About
Version, platform, build number, open-source licence page, the compliance statement, and credits.

## Language and direction

Arabic and English are both complete; the whole interface flips to RTL in Arabic, including
navigation, lists and dialogs. Change it from Settings; the choice is stored in the database.

## No-thumbnail and data-saver modes

Both modes prevent any network image request. Rows become text only: title, source, duration.
This is the fastest and lightest way to browse a large library.
