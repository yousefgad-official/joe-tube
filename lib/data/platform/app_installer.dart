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

  /// started / needs_permission / missing_file / failed
  Future<String> install(String path) async {
    try {
      return await _channel.invokeMethod<String>('install', <String, Object?>{'path': path}) ?? 'failed';
    } on PlatformException {
      return 'failed';
    } on MissingPluginException {
      return 'failed';
    }
  }
}
