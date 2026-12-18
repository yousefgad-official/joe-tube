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

  /// granted / denied / blocked: whether the system will actually show one.
  Future<String> permissionState() async {
    if (!Platform.isAndroid) {
      return 'granted';
    }
    try {
      final String? state = await _channel.invokeMethod<String>('state');
      return state ?? 'unknown';
    } on PlatformException {
      return 'unknown';
    } on MissingPluginException {
      return 'unknown';
    }
  }

  /// Asks the system for the notification permission (Android 13 and later).
  Future<String> requestPermission() async {
    if (!Platform.isAndroid) {
      return 'granted';
    }
    try {
      final String? state = await _channel.invokeMethod<String>('request');
      return state ?? 'unknown';
    } on PlatformException {
      return 'unknown';
    } on MissingPluginException {
      return 'unknown';
    }
  }

  Future<void> openSystemSettings() async {
    if (!Platform.isAndroid) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('openSettings');
    } on PlatformException {
      // Nothing else to do.
    } on MissingPluginException {
      // Nothing else to do.
    }
  }

  Future<void> downloadFinished(String title, {String? path, String? taskId}) async {
    await _post(title, path, taskId);
  }

  Future<void> downloadFailed(String title, String reason, {String? taskId}) async {
    await _post(title, reason, taskId);
  }

  Future<void> _post(String title, String? body, [String? taskId]) async {
    _inApp.insert(0, AppNotification(title: title, body: body, at: DateTime.now()));
    if (_inApp.length > 50) {
      _inApp.removeLast();
    }
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>('show', <String, Object?>{
          'title': title,
          'body': body ?? '',
          'taskId': taskId ?? '',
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
