# Adult-content filter

Joe Tube ships an adult-content filter that runs entirely on the device, with no
server and no account. It applies the same verdict in three places: showing a
result, playing a video, and downloading one.

## What it does

1. **Domain blocklist, bundled in the APK.**
   `assets/filter/blocked_domains.txt` holds one host per line. A blocked host also
   blocks its subdomains, so `m.example.com` is caught by `example.com`. The list is
   checked against the link before analysis, before playback and before a download
   starts. It works with no network connection.
2. **Age gate on extracted metadata.**
   yt-dlp reports the source's own age restriction as `age_limit`. Any video with
   `age_limit >= 18` is refused, and search results carrying that value are dropped
   before they reach the UI.
3. **One gate for every path.**
   `ContentFilter.allowsVideo()` is the single call the UI makes. Downloads go through
   the same gate as playback, so a blocked link cannot be saved by starting a download
   directly.

The list can be extended at runtime with plain text (`ContentFilter.load(extraListText:)`),
so a future settings screen or a text file can add hosts without shipping a new APK.

## Turning it off

The filter is on by default and is meant to stay on. Disabling it is deliberately
awkward: it needs a two-step confirmation in Settings (an explicit toggle followed by a
confirm dialog that states what will change). A single stray tap cannot switch it off,
and nothing else in the app changes the setting. `ContentFilter.setEnabled()` is only
called from that confirmed flow.

## Limits, stated plainly

- The domain list is not exhaustive. It covers the widely known sites; new or obscure
  domains will not be on it until it is updated.
- The age gate only works as well as the source's metadata. A source that does not
  report an age restriction will not be caught by it. yt-dlp reports YouTube's own
  age restriction, but a site that hosts adult content without declaring it will pass.
- There is no image or audio analysis, no hash matching, and no machine learning in the
  app. Adding any of those would need a model and a much larger APK.
- YouTube's own "restricted mode" is a website preference tied to an account or a
  network, and yt-dlp does not expose it as an option. Joe Tube therefore cannot force
  YouTube restricted mode through extraction; it relies on the age gate and the domain
  list instead. This is a real gap and is stated here rather than hidden.
- The filter runs before a request is made, so it cannot stop a redirect that a blocked
  host performs after the fact; the player opens the resolved stream URL, which comes
  from the extractor, not from a browser.
