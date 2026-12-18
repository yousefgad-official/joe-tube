import 'dart:io';

import 'package:flutter/services.dart';

/// Hands a downloaded APK to the system installer.
///
/// Android only shows the installer when the user has allowed installs from Joe
/// Tube; when they have not, the platform side opens that switch and reports
/// back so the screen can explain what to do.
class AppInstaller {
  AppInstaller({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('joetube/updater');

  final MethodChannel _channel;

  Future<bool> canInstall() async {
    try {
      return await _channel.invokeMethod<bool>('canInstall') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// True when the APK carries the same signing certificate as this build.
  /// Anything else is not an update of this app, whatever it calls itself.
  Future<bool> sameSignature(String path) async {
    try {
      return await _channel
              .invokeMethod<bool>('sameSignature', <String, Object?>{'path': path}) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// started / needs_permission / missing_file / wrong_signature / failed
  ///
  /// On Windows the downloaded file is the installer itself: running it is the
  /// update, and it installs over the old build because the installer carries
  /// the same AppId. The signing check is Android's, since a Windows installer
  /// is verified by its sha256 and by the publisher the user sees when it runs.
  Future<String> install(String path) async {
    if (!Platform.isAndroid) {
      try {
        final File file = File(path);
        if (!file.existsSync()) {
          return 'missing_file';
        }
        await Process.start(path, const <String>[], mode: ProcessStartMode.detached);
        return 'started';
      } catch (_) {
        return 'failed';
      }
    }
    try {
      return await _channel.invokeMethod<String>('install', <String, Object?>{'path': path}) ?? 'failed';
    } on PlatformException {
      return 'failed';
    } on MissingPluginException {
      return 'failed';
    }
  }
}
