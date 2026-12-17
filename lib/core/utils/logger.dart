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
      try {
        _logFile!.writeAsStringSync('$line\n', mode: FileMode.append, flush: false);
      } catch (_) {
        // Logging must never break playback or downloads.
      }
    }
  }

  List<String> recentLines({int limit = 200}) {
    if (_ring.length <= limit) {
      return List<String>.unmodifiable(_ring);
    }
    return List<String>.unmodifiable(_ring.sublist(_ring.length - limit));
  }
}
