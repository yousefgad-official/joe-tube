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

  /// True when the connection may cost the user money, false when it is free,
  /// and null when the answer could not be read. Null is not false: a download
  /// that promised to wait for Wi-Fi must not treat a failed lookup as consent.
  Future<bool?> isMetered() async {
    if (!Platform.isAndroid) {
      return false;
    }
    try {
      final String? value = await _channel.invokeMethod<String>('isMetered');
      switch (value) {
        case 'metered':
          return true;
        case 'unmetered':
          return false;
        default:
          return null;
      }
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
