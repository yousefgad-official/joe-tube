import 'dart:io';

import 'package:flutter/foundation.dart';

enum LogLevel { debug, info, warning, error }

/// Lightweight structured logger. Writes to the Flutter console and, when a
/// log directory is provided, appends to a rotating daily file.
class AppLogger {
  AppLogger._();

  static final AppLogger instance = AppLogger._();

  final List<String> _ring = <String>[];
  File? _logFile;
  bool _fileEnabled = false;

  void attachFile(String directoryPath) {
    final Directory dir = Directory(directoryPath);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final DateTime now = DateTime.now();
    final String stamp =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    _logFile = File('${dir.path}/joetube-$stamp.log');
    _fileEnabled = true;
  }

  void debug(String message, [Object? error]) => _write(LogLevel.debug, message, error);
  void info(String message, [Object? error]) => _write(LogLevel.info, message, error);
  void warning(String message, [Object? error]) => _write(LogLevel.warning, message, error);
  void error(String message, [Object? error]) => _write(LogLevel.error, message, error);

  void _write(LogLevel level, String message, Object? error) {
    final String line =
        '${DateTime.now().toIso8601String()} [${level.name.toUpperCase()}] $message${error == null ? '' : ' | $error'}';
    _ring.add(line);
    if (_ring.length > 500) {
      _ring.removeAt(0);
    }
    if (kDebugMode) {
      // ignore: avoid_print
      print(line);
    }
    if (_fileEnabled && _logFile != null) {
      // Queued, not written on the main isolate: yt-dlp logs a lot, and a
      // synchronous write per line shows up as jank during a download.
      _pending.add(line);
      _flushSoon();
    }
  }

  final List<String> _pending = <String>[];
  bool _flushScheduled = false;

  void _flushSoon() {
    if (_flushScheduled) {
      return;
    }
    _flushScheduled = true;
    // A microtask keeps the write off the frame that logged it.
    Future<void>.microtask(() async {
      _flushScheduled = false;
      if (_pending.isEmpty) {
        return;
      }
      final List<String> batch = List<String>.from(_pending);
      _pending.clear();
      try {
        await _logFile?.writeAsString('${batch.join('\n')}\n', mode: FileMode.append, flush: false);
        await _pruneOldFiles();
      } catch (_) {
        // Logging must never break playback or downloads.
      }
    });
  }

  /// Keeps a week of logs. A file per day that is never removed grows without a
  /// limit on a phone that is used every day.
  Future<void> _pruneOldFiles() async {
    final File? file = _logFile;
    if (file == null) {
      return;
    }
    final DateTime now = DateTime.now();
    if (_prunedOn != null && now.difference(_prunedOn!).inHours < 6) {
      return;
    }
    _prunedOn = now;
    final Directory dir = file.parent;
    final DateTime cutoff = now.subtract(const Duration(days: 7));
    try {
      await for (final FileSystemEntity entity in dir.list()) {
        if (entity is! File || !entity.path.endsWith('.log')) {
          continue;
        }
        final FileStat stat = await entity.stat();
        if (stat.modified.isBefore(cutoff)) {
          await entity.delete();
        }
      }
    } catch (_) {
      // A log folder we cannot tidy is not worth an error.
    }
  }

  DateTime? _prunedOn;

  List<String> recentLines({int limit = 200}) {
    if (_ring.length <= limit) {
      return List<String>.unmodifiable(_ring);
    }
    return List<String>.unmodifiable(_ring.sublist(_ring.length - limit));
  }
}
