import 'dart:io';

import 'package:flutter/services.dart';

/// Free space on the device.
///
/// Desktop asks `df`; Android asks the platform StatFs channel. Returns null
/// when the platform cannot answer, and the UI shows an unknown value rather
/// than a made-up number.
class DiskInfo {
  static const MethodChannel _channel = MethodChannel('joetube/storage');

  Future<int?> freeBytes(String path) async {
    try {
      if (Platform.isAndroid) {
        return await _channel.invokeMethod<int>('freeBytes', <String, Object?>{'path': path});
      }
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        final ProcessResult result = Platform.isWindows
            ? await Process.run('wmic', <String>['logicaldisk', 'get', 'size,freespace,caption'])
            : await Process.run('df', <String>['-k', path]);
        if (result.exitCode != 0) {
          return null;
        }
        return _parse(result.stdout.toString(), platform: Platform.isWindows);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  int? _parse(String output, {required bool platform}) {
    final List<String> lines = output
        .split('\n')
        .map((String l) => l.trim())
        .where((String l) => l.isNotEmpty)
        .toList(growable: false);
    if (lines.length < 2) {
      return null;
    }
    if (platform) {
      // wmic rows: Caption FreeSpace Size
      for (final String line in lines.skip(1)) {
        final List<String> parts = line.split(RegExp(r'\s+'));
        if (parts.length >= 2) {
          final int? free = int.tryParse(parts[1]);
          if (free != null) {
            return free;
          }
        }
      }
      return null;
    }
    final List<String> parts = lines[1].split(RegExp(r'\s+'));
    if (parts.length < 4) {
      return null;
    }
    final int? kb = int.tryParse(parts[3]);
    return kb == null ? null : kb * 1024;
  }
}
