/// Static application identity and limits.
class AppConstants {
  const AppConstants._();

  static const String appName = 'Joe Tube';
  static const String appTagline = 'Video, audio and media, on your terms.';
  static const String version = '2.9.3';
  static const int buildNumber = 293;
  static const String releaseName = 'JOE TUBE';
  // The version itself lives in pubspec.yaml and is read from the build; a
  // second copy here would go stale, which is exactly what happened to the
  // old 'v2.0' string.

  /// The credit line the client asked for, word for word. It lives here so it
  /// exists once and a test can hold it to the exact wording.
  static const String creditLine = 'Programmed by Eng. Youssef Gad';

  static const String databaseName = 'joetube.db';
  static const int databaseVersion = 6;

  static const int maxConcurrentDownloadsDefault = 3;

  /// How many downloads the native bridge runs at once. The queue can hold 100,
  /// but yt-dlp is a Python process per file: three at a time keeps the phone
  /// responsive and stops the search screen queueing behind the downloads.
  static const int nativeDownloadConcurrency = 3;
  /// The setting accepts up to 100 downloads, but only [nativeDownloadConcurrency]
  /// to 8 of them run at once: each one is a full yt-dlp process, and the rest
  /// wait their turn in the queue. The settings screen says so in words.
  static const int maxConcurrentDownloadsLimit = 100;

  /// What the native side actually runs at once, whatever the setting says.
  static const int maxSimultaneousDownloads = 8;
  static const int downloadChunkSizeBytes = 64 * 1024;

  static const Duration searchDebounce = Duration(milliseconds: 350);
  static const Duration speedSampleWindow = Duration(seconds: 2);

  static const String youtubeWatchBase = 'https://www.youtube.com/watch?v=';
  static const String youtubeApiBase = 'https://www.googleapis.com/youtube/v3';

  /// Folder layout used by the automatic file organiser.
  static const List<String> videoQualityFolders = <String>[
    'HD',
    'Full_HD',
    '2K',
    '4K',
    '8K',
  ];

  static const List<String> audioFormatFolders = <String>[
    'MP3',
    'FLAC',
    'M4A',
    'AAC',
    'WAV',
    'OPUS',
  ];

  /// Container formats the download engine can write without re-encoding.
  static const List<String> supportedVideoContainers = <String>[
    'mp4',
    'webm',
    'mkv',
    'mov',
  ];

  static const List<String> supportedAudioContainers = <String>[
    'mp3',
    'm4a',
    'aac',
    'wav',
    'flac',
    'opus',
    'ogg',
  ];
}
