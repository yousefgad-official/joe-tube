/// User settings. Persisted as key/value rows in SQLite so new keys can be
/// added without a schema migration.
class AppSettings {
  const AppSettings({
    this.themeMode = 'dark',
    this.textScale = 1.0,
    this.localeCode = 'ar',
    this.hideThumbnails = false,
    this.dataSaver = false,
    this.libraryViewMode = 'list',
    this.privateMode = false,
    this.downloadFolder,
    this.concurrentDownloads = 3,
    this.speedLimitKbps = 0,
    this.wifiOnly = false,
    this.askQuality = true,
    this.defaultVideoQuality = '1080p',
    this.autoRename = true,
    this.skipDuplicates = true,
    this.organizeFolders = true,
    this.notificationsEnabled = true,
    this.autoPlayNext = true,
    this.playbackSpeed = 1.0,
    this.equalizerBands = const <double>[0, 0, 0, 0, 0],
    this.startWithWindows = false,
    this.keepInTray = true,
    this.audioRepeatMode = 'off',
    this.audioShuffle = false,
    this.youtubeSearchEnabled = false,
    this.hasYoutubeApiKey = false,
    this.searchYoutube = false,
    this.lastBackupAt,
    this.lastUpdateCheckAt,
    this.downloadPlaylists = false,
    this.autoUpdateCheck = false,
  });

  final String themeMode;

  /// 0.85 to 1.4: the whole app scales with this.
  final double textScale;
  final String localeCode;
  final bool hideThumbnails;
  final bool dataSaver;
  final String libraryViewMode;
  final bool privateMode;
  final String? downloadFolder;
  final int concurrentDownloads;
  final int speedLimitKbps;
  final bool wifiOnly;
  final bool askQuality;
  final String defaultVideoQuality;
  final bool autoRename;
  final bool skipDuplicates;
  final bool organizeFolders;
  final bool notificationsEnabled;
  final bool autoPlayNext;
  final double playbackSpeed;
  final List<double> equalizerBands;
  final bool startWithWindows;
  final bool keepInTray;
  final String audioRepeatMode;
  final bool audioShuffle;
  final bool youtubeSearchEnabled;
  final bool hasYoutubeApiKey;
  final bool searchYoutube;
  final String? lastBackupAt;

  /// ISO time of the last update check, so the daily check runs once a day and
  /// not on every launch.
  final String? lastUpdateCheckAt;

  /// A playlist link downloads the whole list instead of its first video.
  final bool downloadPlaylists;

  /// Off by default: an app that phones home on every launch is not what the
  /// user asked for. Turned on, it looks once every 24 hours.
  final bool autoUpdateCheck;

  bool get thumbnailsAllowed => !hideThumbnails && !dataSaver;

  AppSettings copyWith({
    String? themeMode,
    double? textScale,
    String? localeCode,
    bool? hideThumbnails,
    bool? dataSaver,
    String? libraryViewMode,
    bool? privateMode,
    String? downloadFolder,
    int? concurrentDownloads,
    int? speedLimitKbps,
    bool? wifiOnly,
    bool? askQuality,
    String? defaultVideoQuality,
    bool? autoRename,
    bool? skipDuplicates,
    bool? organizeFolders,
    bool? notificationsEnabled,
    bool? autoPlayNext,
    double? playbackSpeed,
    List<double>? equalizerBands,
    bool? startWithWindows,
    bool? keepInTray,
    String? audioRepeatMode,
    bool? audioShuffle,
    bool? youtubeSearchEnabled,
    bool? hasYoutubeApiKey,
    bool? searchYoutube,
    String? lastBackupAt,
    String? lastUpdateCheckAt,
    bool? downloadPlaylists,
    bool? autoUpdateCheck,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      textScale: textScale ?? this.textScale,
      localeCode: localeCode ?? this.localeCode,
      hideThumbnails: hideThumbnails ?? this.hideThumbnails,
      dataSaver: dataSaver ?? this.dataSaver,
      libraryViewMode: libraryViewMode ?? this.libraryViewMode,
      privateMode: privateMode ?? this.privateMode,
      downloadFolder: downloadFolder ?? this.downloadFolder,
      concurrentDownloads: concurrentDownloads ?? this.concurrentDownloads,
      speedLimitKbps: speedLimitKbps ?? this.speedLimitKbps,
      wifiOnly: wifiOnly ?? this.wifiOnly,
      askQuality: askQuality ?? this.askQuality,
      defaultVideoQuality: defaultVideoQuality ?? this.defaultVideoQuality,
      autoRename: autoRename ?? this.autoRename,
      skipDuplicates: skipDuplicates ?? this.skipDuplicates,
      organizeFolders: organizeFolders ?? this.organizeFolders,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      autoPlayNext: autoPlayNext ?? this.autoPlayNext,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      equalizerBands: equalizerBands ?? this.equalizerBands,
      startWithWindows: startWithWindows ?? this.startWithWindows,
      keepInTray: keepInTray ?? this.keepInTray,
      audioRepeatMode: audioRepeatMode ?? this.audioRepeatMode,
      audioShuffle: audioShuffle ?? this.audioShuffle,
      youtubeSearchEnabled: youtubeSearchEnabled ?? this.youtubeSearchEnabled,
      hasYoutubeApiKey: hasYoutubeApiKey ?? this.hasYoutubeApiKey,
      searchYoutube: searchYoutube ?? this.searchYoutube,
      lastBackupAt: lastBackupAt ?? this.lastBackupAt,
      lastUpdateCheckAt: lastUpdateCheckAt ?? this.lastUpdateCheckAt,
      downloadPlaylists: downloadPlaylists ?? this.downloadPlaylists,
      autoUpdateCheck: autoUpdateCheck ?? this.autoUpdateCheck,
    );
  }

  Map<String, String> toMap() => <String, String>{
        'themeMode': themeMode,
        'textScale': '$textScale',
        'localeCode': localeCode,
        'hideThumbnails': '$hideThumbnails',
        'dataSaver': '$dataSaver',
        'libraryViewMode': libraryViewMode,
        'privateMode': '$privateMode',
        if (downloadFolder != null) 'downloadFolder': downloadFolder!,
        'concurrentDownloads': '$concurrentDownloads',
        'speedLimitKbps': '$speedLimitKbps',
        'wifiOnly': '$wifiOnly',
        'askQuality': '$askQuality',
        'defaultVideoQuality': defaultVideoQuality,
        'autoRename': '$autoRename',
        'skipDuplicates': '$skipDuplicates',
        'organizeFolders': '$organizeFolders',
        'notificationsEnabled': '$notificationsEnabled',
        'autoPlayNext': '$autoPlayNext',
        'playbackSpeed': '$playbackSpeed',
        'equalizerBands': equalizerBands.join(','),
        'startWithWindows': '$startWithWindows',
        'keepInTray': '$keepInTray',
        'audioRepeatMode': audioRepeatMode,
        'audioShuffle': '$audioShuffle',
        'youtubeSearchEnabled': '$youtubeSearchEnabled',
        'hasYoutubeApiKey': '$hasYoutubeApiKey',
        'searchYoutube': '$searchYoutube',
        if (lastBackupAt != null) 'lastBackupAt': lastBackupAt!,
        if (lastUpdateCheckAt != null) 'lastUpdateCheckAt': lastUpdateCheckAt!,
        'downloadPlaylists': '$downloadPlaylists',
        'autoUpdateCheck': '$autoUpdateCheck',
      };

  factory AppSettings.fromMap(Map<String, String> map) {
    final AppSettings defaults = const AppSettings();
    bool readBool(String key, bool fallback) {
      final String? raw = map[key];
      if (raw == null) {
        return fallback;
      }
      return raw == 'true';
    }

    int readInt(String key, int fallback) => int.tryParse(map[key] ?? '') ?? fallback;
    double readDouble(String key, double fallback) => double.tryParse(map[key] ?? '') ?? fallback;
    List<double> readBands() {
      final String? raw = map['equalizerBands'];
      if (raw == null || raw.isEmpty) {
        return defaults.equalizerBands;
      }
      final List<double> parsed = raw
          .split(',')
          .map((String part) => double.tryParse(part) ?? 0)
          .toList(growable: false);
      return parsed.length == 5 ? parsed : defaults.equalizerBands;
    }

    return AppSettings(
      themeMode: map['themeMode'] ?? defaults.themeMode,
      textScale: (double.tryParse(map['textScale'] ?? '') ?? defaults.textScale)
          .clamp(0.85, 1.4)
          .toDouble(),
      localeCode: map['localeCode'] ?? defaults.localeCode,
      hideThumbnails: readBool('hideThumbnails', defaults.hideThumbnails),
      dataSaver: readBool('dataSaver', defaults.dataSaver),
      libraryViewMode: map['libraryViewMode'] ?? defaults.libraryViewMode,
      privateMode: readBool('privateMode', defaults.privateMode),
      downloadFolder: map['downloadFolder'],
      concurrentDownloads: readInt('concurrentDownloads', defaults.concurrentDownloads),
      speedLimitKbps: readInt('speedLimitKbps', defaults.speedLimitKbps),
      wifiOnly: readBool('wifiOnly', defaults.wifiOnly),
      askQuality: readBool('askQuality', defaults.askQuality),
      defaultVideoQuality: map['defaultVideoQuality'] ?? defaults.defaultVideoQuality,
      autoRename: readBool('autoRename', defaults.autoRename),
      skipDuplicates: readBool('skipDuplicates', defaults.skipDuplicates),
      organizeFolders: readBool('organizeFolders', defaults.organizeFolders),
      notificationsEnabled: readBool('notificationsEnabled', defaults.notificationsEnabled),
      autoPlayNext: readBool('autoPlayNext', defaults.autoPlayNext),
      playbackSpeed: readDouble('playbackSpeed', defaults.playbackSpeed),
      equalizerBands: readBands(),
      startWithWindows: readBool('startWithWindows', defaults.startWithWindows),
      keepInTray: readBool('keepInTray', defaults.keepInTray),
      audioRepeatMode: map['audioRepeatMode'] ?? defaults.audioRepeatMode,
      audioShuffle: readBool('audioShuffle', defaults.audioShuffle),
      youtubeSearchEnabled: readBool('youtubeSearchEnabled', defaults.youtubeSearchEnabled),
      hasYoutubeApiKey: readBool('hasYoutubeApiKey', defaults.hasYoutubeApiKey),
      searchYoutube: readBool('searchYoutube', defaults.searchYoutube),
      lastBackupAt: map['lastBackupAt'],
      lastUpdateCheckAt: map['lastUpdateCheckAt'],
      downloadPlaylists: readBool('downloadPlaylists', defaults.downloadPlaylists),
      autoUpdateCheck: readBool('autoUpdateCheck', defaults.autoUpdateCheck),
    );
  }
}
