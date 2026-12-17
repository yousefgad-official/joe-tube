import 'dart:io';

import 'package:flutter/services.dart';

/// Download notifications.
///
/// Android posts a real system notification through the native channel.
/// Desktop keeps them in the in-app notification centre, which the bell in the
/// shell reads.
class NotificationService {
  NotificationService();

  static const MethodChannel _channel = MethodChannel('joetube/notifications');

  final List<AppNotification> _inApp = <AppNotification>[];

  List<AppNotification> get notifications => List<AppNotification>.unmodifiable(_inApp);

  Future<void> downloadFinished(String title, {String? path}) async {
    await _post(title, path);
  }

  Future<void> downloadFailed(String title, String reason) async {
    await _post(title, reason);
  }

  Future<void> _post(String title, String? body) async {
    _inApp.insert(0, AppNotification(title: title, body: body, at: DateTime.now()));
    if (_inApp.length > 50) {
      _inApp.removeLast();
    }
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>('show', <String, Object?>{
          'title': title,
          'body': body ?? '',
        });
      } on PlatformException {
        // A notification is a nicety; never fail a download because of it.
      } on MissingPluginException {
        // Same.
      }
    }
  }

  void clear() => _inApp.clear();
}

class AppNotification {
  const AppNotification({required this.title, required this.body, required this.at});

  final String title;
  final String? body;
  final DateTime at;
}
