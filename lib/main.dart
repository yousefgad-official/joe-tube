import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'app.dart';
import 'app_services.dart';
import 'core/constants/app_constants.dart';
import 'core/utils/logger.dart';
import 'presentation/screens/startup/startup_failure_screen.dart';

/// The handle has to outlive main: a SemanticsHandle that is garbage collected
/// disposes the accessibility tree it turned on, which is why the dump was
/// empty even with the call in place.
SemanticsHandle? _semanticsHandle;

Future<void> main() async {
  final Stopwatch boot = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  // The accessibility tree is what a screen reader reads and what Android's
  // own UI automation sees. Left to its default it is built only when an
  // accessibility service asks, so a phone with no reader installed exposes
  // nothing: TalkBack users get silence, and any UI test sees an empty screen.
  _semanticsHandle = SemanticsBinding.instance.ensureSemantics();
  // ignore: avoid_print
  AppLogger.instance.debug('boot main_start');

  // Background audio on Android needs the media session registered before any
  // player is created. On desktop it is a no-op.
  // Background audio must never take the app down with it: if the media
  // browser cannot bind, the app still starts and plays in the foreground.
  try {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.joetube.app.channel.audio',
      androidNotificationChannelName: 'Joe Tube playback',
      androidNotificationOngoing: true,
    );
  } catch (error, stack) {
    AppLogger.instance.warning('Background audio unavailable: $error\n$stack');
  }

  // Arabic month names come from intl's locale data; without this the first
  // date rendered in Arabic throws instead of formatting.
  try {
    await initializeDateFormatting();
  } catch (error) {
    AppLogger.instance.warning('Date formatting unavailable: $error');
  }

  final AppServices services = AppServices();
  Object? startupError;
  try {
    await services.initialize();
  } catch (error, stack) {
    // A slow cold start can leave the first database open unfinished; the app
    // still has to reach its first frame instead of dying before runApp.
    AppLogger.instance.error('Startup work failed: $error\n$stack');
    startupError = error;
  }

  final Object? failure = startupError;
  if (failure != null) {
    // A database that will not open used to boot the normal app anyway: every
    // screen came up empty and the only thing that said anything was a log line
    // the user cannot read. An empty app reads as lost data, so the first frame
    // is one screen that says what happened and retries the same open.
    runApp(StartupFailureScreen(
      error: failure,
      onRetry: () async {
        await services.initialize();
        runApp(JoeTubeApp(services: services));
      },
    ));
    return;
  }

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

  WidgetsBinding.instance.addPostFrameCallback((_) {
    // ignore: avoid_print
    AppLogger.instance.debug(
      'first frame ms=${boot.elapsedMilliseconds} semantics=${_semanticsHandle != null}',
    );
    // yt-dlp costs about half a minute the first time it is touched (Python,
    // ffmpeg, the JavaScript check). Starting it here spends that on the first
    // screen instead of on the first search, which used to sit at 36 seconds.
    unawaited(services.ytdlp.warmUp());
    // Android 13 and later drops every notification until POST_NOTIFICATIONS is
    // granted, so ask once, right after the first frame instead of at the moment
    // a download finishes (a post before the answer would be lost).
    services.notificationService.permissionState().then((String state) {
      if (state != 'granted') {
        services.notificationService.requestPermission();
      }
    });
  });
  runApp(JoeTubeApp(services: services));
}

/// Desktop window sizing and tray integration are handled by the native
/// Windows runner (windows/runner/main.cpp) in this build; see
/// docs/KNOWN_LIMITATIONS.md for what is not wired yet.
Future<void> _initDesktop() async {
  AppLogger.instance.info('Desktop window initialised by the native runner');
}
