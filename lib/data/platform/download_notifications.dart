import 'dart:async';

import 'package:flutter/services.dart';

import '../../core/utils/error_text.dart';
import '../../domain/entities/download_task.dart';

/// The download queue's own notifications.
///
/// Android shows one notification per running file with a live percentage and a
/// live speed, a "pause all" action, and a "converting/merging" state, and keeps
/// them alive while the screen is off through a foreground service. Desktop and
/// tests get a no-op, so nothing below the UI has to branch on the platform.
class DownloadNotifications {
  DownloadNotifications({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('joetube/downloads') {
    _channel.setMethodCallHandler(_handle);
  }

  final MethodChannel _channel;

  /// Set by the provider: the notification's "pause all" button lands here.
  Future<void> Function()? onPauseAll;

  DateTime _lastPush = DateTime.fromMillisecondsSinceEpoch(0);
  static const Duration _minGap = Duration(milliseconds: 700);

  Future<dynamic> _handle(MethodCall call) async {
    if (call.method == 'pauseAll') {
      await onPauseAll?.call();
    }
    return null;
  }

  /// Pushes the whole active queue. Throttled: a fast download reports progress
  /// many times a second and rebuilding the notification that often costs frames.
  Future<void> update(List<DownloadTask> tasks, {bool force = false}) async {
    final DateTime now = DateTime.now();
    if (!force && now.difference(_lastPush) < _minGap) {
      return;
    }
    _lastPush = now;
    try {
      await _channel.invokeMethod<void>('update', <String, Object?>{
        'items': tasks.map(_toMap).toList(growable: false),
      });
    } on PlatformException {
      // A notification is a nicety; never fail a download because of it.
    } on MissingPluginException {
      // Desktop and tests.
    }
  }

  /// A finished download says so once, and stays until the user taps it.
  /// Tapping opens the app on that download.
  Future<void> completed(DownloadTask task) => _event('completed', task);

  /// A failed download says why, once, and opens the row that failed.
  Future<void> failed(DownloadTask task) => _event('failed', task);

  Future<void> _event(String kind, DownloadTask task) async {
    try {
      await _channel.invokeMethod<void>('event', <String, Object?>{
        'kind': kind,
        'id': task.id,
        'title': task.title,
        'reason': ErrorText.code(task.errorMessage ?? ''),
      });
    } on PlatformException {
      // A notification is a nicety; never fail a download because of it.
    } on MissingPluginException {
      // Desktop and tests.
    }
  }

  Map<String, Object?> _toMap(DownloadTask task) {
    final int percent = (task.progress * 100).round().clamp(0, 100);
    return <String, Object?>{
      'id': task.id,
      'title': task.title,
      'percent': percent,
      'bytes': _bytes(task.bytesDownloaded, task.totalBytes),
      'speed': task.status.isActive && task.speedBps > 0 ? '${_rate(task.speedBps)}/s' : '',
      'merging': task.status == DownloadStatus.merging,
    };
  }

  static String _bytes(int done, int? total) {
    if (total == null || total <= 0) {
      return _size(done);
    }
    return '${_size(done)} / ${_size(total)}';
  }

  static String _size(int bytes) {
    const List<String> units = <String>['B', 'KB', 'MB', 'GB'];
    double value = bytes.toDouble();
    int unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return '${value.toStringAsFixed(unit == 0 ? 0 : 1)} ${units[unit]}';
  }

  static String _rate(double bytesPerSecond) => _size(bytesPerSecond.round());
}
