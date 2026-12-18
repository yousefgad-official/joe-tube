import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Resolves the folders Joe Tube reads and writes.
///
/// The download root can be overridden by the user from Settings; everything
/// else stays inside the app support directory.
class AppPaths {
  AppPaths({String? downloadRootOverride, String? supportRootOverride})
      : _downloadRootOverride = downloadRootOverride,
        _supportRootOverride = supportRootOverride;

  final String? _supportRootOverride;

  String? _downloadRootOverride;

  Directory? _supportDir;
  Directory? _downloadRoot;

  Future<Directory> supportDirectory() async {
    final Directory? cached = _supportDir;
    if (cached != null && cached.existsSync()) {
      return cached;
    }
    final Directory dir = _supportRootOverride != null
        ? Directory(_supportRootOverride)
        : await getApplicationSupportDirectory();
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    _supportDir = dir;
    return dir;
  }

  /// Applies the folder chosen in Settings.
  void setDownloadRoot(String? path) {
    _downloadRootOverride = path;
    _downloadRoot = null;
  }

  Future<Directory> downloadRoot({String? override}) async {
    final String? chosen = override ?? _downloadRootOverride;
    final Directory? cached = _downloadRoot;
    if (chosen == null && cached != null && cached.existsSync()) {
      return cached;
    }
    final Directory base = chosen != null && chosen.isNotEmpty
        ? Directory(chosen)
        : Directory(p.join((await supportDirectory()).path, 'Downloads'));
    if (!base.existsSync()) {
      base.createSync(recursive: true);
    }
    _downloadRoot = base;
    return base;
  }

  Future<Directory> subfolder(String name, {String? override}) async {
    final Directory root = await downloadRoot(override: override);
    final Directory dir = Directory(p.join(root.path, name));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  Future<Directory> cacheDirectory() async {
    final Directory dir = Directory(p.join((await supportDirectory()).path, 'cache'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  Future<Directory> logDirectory() async {
    final Directory dir = Directory(p.join((await supportDirectory()).path, 'logs'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  Future<Directory> backupDirectory() async {
    final Directory dir = Directory(p.join((await supportDirectory()).path, 'backups'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir;
  }
}
