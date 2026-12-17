import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'app.dart';
import 'app_services.dart';
import 'core/constants/app_constants.dart';
import 'core/utils/logger.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Background audio on Android needs the media session registered before any
  // player is created. On desktop it is a no-op.
  try {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.joetube.app.channel.audio',
      androidNotificationChannelName: 'Joe Tube playback',
      androidNotificationOngoing: true,
    );
  } catch (error) {
    AppLogger.instance.warning('Background audio unavailable', error);
  }

  final AppServices services = AppServices();
  await services.initialize();

  try {
    final Directory logs = await services.paths.logDirectory();
    AppLogger.instance.attachFile(logs.path);
  } catch (_) {
    // Logging to a file is best effort.
  }
  AppLogger.instance.info('${AppConstants.appName} ${AppConstants.version} starting on ${Platform.operatingSystem}');

  if (Platform.isWindows) {
    await _initDesktop();
  }

  runApp(JoeTubeApp(services: services));
}

/// Desktop window sizing and tray integration are handled by the native
/// Windows runner (windows/runner/main.cpp) in this build; see
/// docs/KNOWN_LIMITATIONS.md for what is not wired yet.
Future<void> _initDesktop() async {
  AppLogger.instance.info('Desktop window initialised by the native runner');
}
