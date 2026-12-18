import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/utils/logger.dart';
import '../../data/audio/audio_extractor.dart';
import '../../domain/entities/app_settings.dart';

/// Holds user settings and pushes changes straight into SQLite.
class SettingsProvider extends ChangeNotifier {
  SettingsProvider(this._services);

  final AppServices _services;

  AppSettings _settings = const AppSettings();
  bool _loaded = false;
  ExtractionCapability _extraction = ExtractionCapability.unavailable;

  AppSettings get settings => _settings;

  bool get loaded => _loaded;

  ExtractionCapability get extractionCapability => _extraction;

  ThemeMode get themeMode => switch (_settings.themeMode) {
        'light' => ThemeMode.light,
        'system' => ThemeMode.system,
        _ => ThemeMode.dark,
      };

  Locale get locale => Locale(_settings.localeCode);

  Future<void> load() async {
    try {
      _settings = await _services.settingsRepository.load();
      _extraction = await _services.audioExtractor.capability();
    } catch (error) {
      AppLogger.instance.error('Could not load settings', error);
    }
    _loaded = true;
    // Settings are the source of truth; the engine starts with defaults, so the
    // stored values have to be pushed in or they do nothing after a restart.
    _applyToEngine(_settings);
    notifyListeners();
  }

  void _applyToEngine(AppSettings settings) {
    try {
      _services.downloadEngine
        ..setMaxConcurrent(settings.concurrentDownloads)
        ..setSpeedLimitKbps(settings.speedLimitKbps)
        ..setWifiOnly(settings.wifiOnly)
        ..setDownloadPlaylists(settings.downloadPlaylists);
      // The native pool follows the stored setting from the first frame.
      unawaited(_services.ytdlp.setConcurrency(settings.concurrentDownloads));
    } catch (error) {
      AppLogger.instance.warning('Could not apply download settings: $error');
    }
  }

  Future<void> _update(AppSettings next) async {
    _settings = next;
    notifyListeners();
    try {
      await _services.settingsRepository.save(next);
    } catch (error) {
      AppLogger.instance.error('Could not save settings', error);
    }
  }

  Future<void> setThemeMode(String value) => _update(_settings.copyWith(themeMode: value));

  double get textScale => _settings.textScale;

  Future<void> setTextScale(double value) =>
      _update(_settings.copyWith(textScale: value.clamp(0.85, 1.4).toDouble()));

  Future<void> setLocale(String code) => _update(_settings.copyWith(localeCode: code));

  Future<void> setHideThumbnails(bool value) => _update(_settings.copyWith(hideThumbnails: value));

  Future<void> setDataSaver(bool value) => _update(_settings.copyWith(dataSaver: value));

  Future<void> setLibraryViewMode(String value) => _update(_settings.copyWith(libraryViewMode: value));

  Future<void> setPrivateMode(bool value) => _update(_settings.copyWith(privateMode: value));

  Future<void> setConcurrentDownloads(int value) async {
    await _update(_settings.copyWith(concurrentDownloads: value));
    _services.downloadEngine.setMaxConcurrent(value);
    // The native pool has to grow with the setting, or the extra downloads sit
    // at 0% with nothing to explain why.
    await _services.ytdlp.setConcurrency(value);
  }

  Future<void> setSpeedLimitKbps(int value) async {
    await _update(_settings.copyWith(speedLimitKbps: value));
    _services.downloadEngine.setSpeedLimitKbps(value);
  }

  Future<void> setWifiOnly(bool value) async {
    await _update(_settings.copyWith(wifiOnly: value));
    _services.downloadEngine.setWifiOnly(value);
  }

  Future<void> setAskQuality(bool value) => _update(_settings.copyWith(askQuality: value));

  Future<void> setAutoUpdateCheck(bool value) =>
      _update(_settings.copyWith(autoUpdateCheck: value));

  Future<void> setDownloadPlaylists(bool value) =>
      _update(_settings.copyWith(downloadPlaylists: value));

  Future<void> setDefaultVideoQuality(String value) => _update(_settings.copyWith(defaultVideoQuality: value));

  Future<void> setAutoRename(bool value) => _update(_settings.copyWith(autoRename: value));

  Future<void> setSkipDuplicates(bool value) => _update(_settings.copyWith(skipDuplicates: value));

  Future<void> setOrganizeFolders(bool value) => _update(_settings.copyWith(organizeFolders: value));

  Future<void> setNotifications(bool value) => _update(_settings.copyWith(notificationsEnabled: value));

  Future<void> setAutoPlayNext(bool value) => _update(_settings.copyWith(autoPlayNext: value));

  Future<void> setPlaybackSpeed(double value) => _update(_settings.copyWith(playbackSpeed: value));

  Future<void> setDownloadFolder(String? path) => _update(_settings.copyWith(downloadFolder: path));

  Future<void> setEqualizerBands(List<double> bands) => _update(_settings.copyWith(equalizerBands: bands));

  Future<void> setAudioRepeat(String mode) => _update(_settings.copyWith(audioRepeatMode: mode));

  Future<void> setAudioShuffle(bool value) => _update(_settings.copyWith(audioShuffle: value));

  Future<void> setStartWithWindows(bool value) => _update(_settings.copyWith(startWithWindows: value));

  Future<void> setKeepInTray(bool value) => _update(_settings.copyWith(keepInTray: value));

  Future<void> setSearchYoutube(bool value) => _update(_settings.copyWith(searchYoutube: value));


  Future<void> refreshExtractionCapability() async {
    _extraction = await _services.audioExtractor.capability();
    notifyListeners();
  }

  Future<void> resetAll() async {
    await _services.settingsRepository.reset();
    _settings = const AppSettings();
    notifyListeners();
  }

  /// Convenience for widgets that need a translated label for the current
  /// language without a build context.
  String t(String key) => AppLocalizations(locale).t(key);
}
