import 'dart:io';

import 'package:flutter/services.dart';

/// Hands a downloaded file to another app: WhatsApp, Telegram, Drive, mail.
/// Android goes through the system chooser with a content:// URI, so the other
/// app never needs access to our private folder.
class ShareService {
  ShareService({bool? android}) : _android = android ?? Platform.isAndroid;

  static const MethodChannel _channel = MethodChannel('joetube/share');

  final bool _android;

  Future<bool> shareFile(String path) async {
    if (!_android) {
      return false;
    }
    try {
      final bool? done = await _channel.invokeMethod<bool>('shareFile', <String, Object?>{
        'path': path,
      });
      return done ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
