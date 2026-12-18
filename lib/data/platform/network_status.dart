import 'dart:io';

import 'package:flutter/services.dart';

/// Whether the connection in use is one the user may be paying for by the byte.
///
/// "Wi-Fi only" is only real if the app asks this before it starts a download.
class NetworkStatus {
  const NetworkStatus();

  static const MethodChannel _channel = MethodChannel('joetube/network');

  Future<String> transport() async {
    if (!Platform.isAndroid) {
      return 'desktop';
    }
    try {
      final String? value = await _channel.invokeMethod<String>('transport');
      return value ?? 'unknown';
    } on PlatformException {
      return 'unknown';
    } on MissingPluginException {
      return 'unknown';
    }
  }

  Future<bool> isMetered() async {
    if (!Platform.isAndroid) {
      return false;
    }
    try {
      final bool? value = await _channel.invokeMethod<bool>('isMetered');
      return value ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
