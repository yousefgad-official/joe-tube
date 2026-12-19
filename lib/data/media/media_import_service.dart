import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';
import '../../core/utils/id_generator.dart';
import '../../core/utils/logger.dart';
import '../../domain/entities/download_task.dart';
import '../../domain/entities/library_entities.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/repositories/local_media_repository.dart';
import '../../domain/repositories/media_repository.dart';

/// Turns files on disk into library items.
class MediaImportService {
  MediaImportService({
    required MediaRepository mediaRepository,
    required LocalMediaRepository localMediaRepository,
  })  : _mediaRepository = mediaRepository,
        _localMediaRepository = localMediaRepository;

  final MediaRepository _mediaRepository;
  final LocalMediaRepository _localMediaRepository;

  static const Map<String, String> _mimeByExtension = <String, String>{
    'mp4': 'video/mp4',
    'm4v': 'video/mp4',
    'webm': 'video/webm',
    'mkv': 'video/x-matroska',
    'mov': 'video/quicktime',
    'avi': 'video/x-msvideo',
    'ts': 'video/mp2t',
    'mp3': 'audio/mpeg',
    'm4a': 'audio/mp4',
    'aac': 'audio/aac',
    'wav': 'audio/wav',
    'flac': 'audio/flac',
    'opus': 'audio/opus',
    'ogg': 'audio/ogg',
  };

  static bool isSupported(String path) {
    final String ext = _extension(path);
    return AppConstants.supportedVideoContainers.contains(ext) ||
        AppConstants.supportedAudioContainers.contains(ext);
  }

  static bool isAudio(String path) => AppConstants.supportedAudioContainers.contains(_extension(path));

  static String _extension(String path) {
    final String cleaned = path.split('?').first;
    final int dot = cleaned.lastIndexOf('.');
    return dot < 0 ? '' : cleaned.substring(dot + 1).toLowerCase();
  }

  static String mimeFor(String path) => _mimeByExtension[_extension(path)] ?? 'application/octet-stream';

  Future<List<MediaItem>> importPaths(List<String> paths) async {
    final List<MediaItem> imported = <MediaItem>[];
    for (final String path in paths) {
      try {
        final MediaItem? item = await importPath(path);
        if (item != null) {
          imported.add(item);
        }
      } catch (error) {
        AppLogger.instance.warning('Import failed for $path', error);
      }
    }
    return imported;
  }

  Future<MediaItem?> importPath(String path) async {
    final File file = File(path);
    if (!file.existsSync() || !isSupported(path)) {
      return null;
    }
    final LocalFile? existing = await _localMediaRepository.fileByPath(path);
    if (existing?.mediaId != null) {
      // Already in the library. Returning null keeps "imported N files" honest:
      // a rescan that finds the same files twice must not report them again.
      return null;
    }
    final int size = file.lengthSync();
    final String id = IdGenerator.next('media');
    final MediaItem item = MediaItem(
      id: id,
      title: p.basenameWithoutExtension(path),
      kind: isAudio(path) ? MediaKind.audio : MediaKind.video,
      sourceType: MediaSourceType.localFile,
      sourceId: path,
      // The folder a file sits in is not who made it.
      author: '',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      mimeType: mimeFor(path),
      sizeBytes: size,
      localPath: path,
      isDownloadable: false,
    );
    await _mediaRepository.upsert(item);
    await _localMediaRepository.addFile(LocalFile(
      id: IdGenerator.next('file'),
      mediaId: id,
      path: path,
      sizeBytes: size,
      mimeType: mimeFor(path),
      addedAt: DateTime.now(),
    ));
    return item;
  }

  /// Called by the download engine when a file finishes, so completed downloads
  /// appear in the library immediately.
  Future<MediaItem?> registerDownload(DownloadTask task) async {
    final String? path = task.filePath;
    if (path == null || !File(path).existsSync()) {
      return null;
    }
    final File file = File(path);
    final MediaItem? existing = await _mediaRepository.findBySource(MediaSourceType.directUrl, task.url);
    final String id = existing?.id ?? IdGenerator.next('media');
    final MediaItem item = MediaItem(
      id: id,
      title: task.title,
      kind: task.isAudioOnly ? MediaKind.audio : MediaKind.video,
      sourceType: MediaSourceType.directUrl,
      sourceId: task.url,
      author: task.sourceLabel,
      createdAt: existing?.createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
      mimeType: mimeFor(path),
      sizeBytes: file.lengthSync(),
      localPath: path,
      isDownloadable: true,
    );
    await _mediaRepository.upsert(item);
    if (await _localMediaRepository.fileByPath(path) == null) {
      await _localMediaRepository.addFile(LocalFile(
        id: IdGenerator.next('file'),
        mediaId: id,
        path: path,
        sizeBytes: item.sizeBytes ?? 0,
        mimeType: item.mimeType ?? 'application/octet-stream',
        addedAt: DateTime.now(),
        checksum: task.checksum,
      ));
    }
    return item;
  }
}
