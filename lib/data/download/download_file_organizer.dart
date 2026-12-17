import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/utils/id_generator.dart';
import '../../domain/entities/download_task.dart';
import '../platform/app_paths.dart';

/// Chooses where a finished file lands, following the folder layout in the
/// specification: Videos/HD, Videos/Full_HD, Videos/4K, Audio/MP3, Playlists.
class DownloadFileOrganizer {
  const DownloadFileOrganizer(this.paths);

  final AppPaths paths;

  Future<Directory> targetDirectory({
    required DownloadTask task,
    bool organize = true,
    String? playlistName,
    String? downloadRootOverride,
  }) async {
    if (!organize) {
      return paths.downloadRoot(override: downloadRootOverride);
    }
    if (playlistName != null && playlistName.isNotEmpty) {
      return paths.subfolder(p.join('Playlists', IdGenerator.slug(playlistName)), override: downloadRootOverride);
    }
    if (task.isAudioOnly) {
      return paths.subfolder(p.join('Audio', task.container.toUpperCase()), override: downloadRootOverride);
    }
    final String? folder = _videoFolder(task.qualityLabel);
    return folder == null
        ? paths.subfolder('Videos', override: downloadRootOverride)
        : paths.subfolder(p.join('Videos', folder), override: downloadRootOverride);
  }

  String? _videoFolder(String? qualityLabel) {
    if (qualityLabel == null) {
      return null;
    }
    final String q = qualityLabel.toLowerCase();
    if (q.contains('4320') || q.contains('8k')) {
      return '8K';
    }
    if (q.contains('2160') || q.contains('4k')) {
      return '4K';
    }
    if (q.contains('1440') || q.contains('2k')) {
      return '2K';
    }
    if (q.contains('1080')) {
      return 'Full_HD';
    }
    if (q.contains('720')) {
      return 'HD';
    }
    return null;
  }

  Future<File> uniqueFile(Directory dir, String title, String container, {bool autoRename = true}) async {
    final String safeTitle = IdGenerator.slug(title);
    final String extension = container.isEmpty ? 'bin' : container.toLowerCase();
    File candidate = File(p.join(dir.path, '$safeTitle.$extension'));
    if (!candidate.existsSync() || !autoRename) {
      return candidate;
    }
    int counter = 1;
    while (candidate.existsSync()) {
      candidate = File(p.join(dir.path, '$safeTitle ($counter).$extension'));
      counter++;
    }
    return candidate;
  }
}
