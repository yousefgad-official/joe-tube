import 'dart:io';

import 'package:flutter/services.dart';

/// Download notifications.
///
/// Android posts a real system notification through the native channel.
/// Desktop keeps them in the in-app notification centre, which the bell in the
/// shell reads.
class NotificationService {
  /// [android] exists so a test can act like the phone it is describing; on a
  /// desktop test runner the real platform is not Android and every system
  /// call would be skipped.
  NotificationService({bool? android}) : _android = android ?? Platform.isAndroid;

  final bool _android;

  static const MethodChannel _channel = MethodChannel('joetube/notifications');

  final List<AppNotification> _inApp = <AppNotification>[];
  int _nextId = 1;

  List<AppNotification> get notifications => List<AppNotification>.unmodifiable(_inApp);

  /// granted / denied / blocked: whether the system will actually show one.
  Future<String> permissionState() async {
    if (!_android) {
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
    if (!_android) {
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
    if (!_android) {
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
    _inApp.insert(0, AppNotification(id: _nextId++, title: title, body: body, at: DateTime.now()));
    if (_inApp.length > 50) {
      _inApp.removeLast();
    }
    if (_android) {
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

  /// Takes a task's system notification away, for a download that was removed
  /// or cancelled. A missing platform is not an error.
  Future<void> cancel(String taskId) async {
    if (!_android || taskId.isEmpty) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('cancel', <String, Object?>{'taskId': taskId});
    } on PlatformException {
      // Nothing to do: the notification is a convenience, not the download.
    } on MissingPluginException {
      // Same.
    }
  }

  void clear() => _inApp.clear();
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.at,
  });

  /// Increases with every new notification, so "seen up to here" is one number.
  final int id;
  final String title;
  final String? body;
  final DateTime at;
}
