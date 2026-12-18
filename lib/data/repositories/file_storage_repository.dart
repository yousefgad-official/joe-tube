import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';
import '../../core/utils/logger.dart';
import '../../domain/entities/library_entities.dart';
import '../../domain/repositories/storage_repository.dart';
import '../platform/app_paths.dart';

/// Real file-system accounting: walks the download folder, classifies files,
/// hashes equal-sized candidates to find true duplicates, and can delete cache
/// and duplicate files.
class FileStorageRepository implements StorageRepository {
  FileStorageRepository(this._paths, {this.diskFreeProvider, this.onFileDeleted});

  /// Called with the path of every file the cleaner removes, so the library can
  /// drop the row that pointed at it.
  final Future<void> Function(String path)? onFileDeleted;

  final AppPaths _paths;
  final Future<int?> Function(String path)? diskFreeProvider;

  @override
  Future<StorageReport> report() async {
    final Directory root = await _paths.downloadRoot();
    final Directory cache = await _paths.cacheDirectory();
    final List<StorageFile> all = <StorageFile>[];
    await _collect(root, all);
    final int cacheBytes = await _directorySize(cache);

    int videoBytes = 0;
    int audioBytes = 0;
    int otherBytes = 0;
    for (final StorageFile file in all) {
      final String ext = file.path.split('.').last.toLowerCase();
      if (AppConstants.supportedVideoContainers.contains(ext) || ext == 'ts') {
        videoBytes += file.sizeBytes;
      } else if (AppConstants.supportedAudioContainers.contains(ext)) {
        audioBytes += file.sizeBytes;
      } else {
        otherBytes += file.sizeBytes;
      }
    }

    final List<StorageFile> largest = List<StorageFile>.from(all)
      ..sort((StorageFile a, StorageFile b) => b.sizeBytes.compareTo(a.sizeBytes));

    final Map<int, List<StorageFile>> bySize = <int, List<StorageFile>>{};
    for (final StorageFile file in all) {
      if (file.sizeBytes <= 0) {
        continue;
      }
      bySize.putIfAbsent(file.sizeBytes, () => <StorageFile>[]).add(file);
    }
    final List<List<StorageFile>> duplicates = <List<StorageFile>>[];
    for (final MapEntry<int, List<StorageFile>> entry in bySize.entries) {
      if (entry.value.length < 2) {
        continue;
      }
      final Map<String, List<StorageFile>> byHash = <String, List<StorageFile>>{};
      for (final StorageFile file in entry.value) {
        final String? hash = file.checksum.isNotEmpty ? file.checksum : await _hash(file.path);
        // Only a real digest can prove two files are the same. A file we could
        // not hash is left out of the grouping entirely.
        if (hash == null) {
          continue;
        }
        byHash.putIfAbsent(hash, () => <StorageFile>[]).add(file);
      }
      for (final List<StorageFile> group in byHash.values) {
        if (group.length > 1) {
          duplicates.add(group);
        }
      }
    }

    final Future<int?> Function(String path)? freeProvider = diskFreeProvider;
    final int? free = freeProvider == null ? null : await freeProvider(root.path);

    return StorageReport(
      videosBytes: videoBytes,
      audioBytes: audioBytes,
      otherBytes: otherBytes,
      cacheBytes: cacheBytes,
      freeBytes: free ?? 0,
      largestFiles: largest.take(10).toList(growable: false),
      duplicateGroups: duplicates,
    );
  }

  Future<void> _collect(Directory dir, List<StorageFile> out) async {
    if (!dir.existsSync()) {
      return;
    }
    try {
      await for (final FileSystemEntity entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          try {
            out.add(StorageFile(path: entity.path, sizeBytes: await entity.length(), checksum: ''));
          } catch (error) {
            AppLogger.instance.warning('Could not stat ${entity.path}', error);
          }
        }
      }
    } catch (error) {
      AppLogger.instance.warning('Could not list ${dir.path}', error);
    }
  }

  Future<int> _directorySize(Directory dir) async {
    int total = 0;
    if (!dir.existsSync()) {
      return 0;
    }
    await for (final FileSystemEntity entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {
          continue;
        }
      }
    }
    return total;
  }

  /// The digest of a file, or null when there is no trustworthy digest: too
  /// large to read here, or unreadable. A null never takes part in duplicate
  /// detection, because "we could not check" is not "these are the same".
  Future<String?> _hash(String path) async {
    try {
      final File file = File(path);
      if (await file.length() > 512 * 1024 * 1024) {
        return null;
      }
      return (await sha256.bind(file.openRead()).first).toString();
    } catch (error) {
      AppLogger.instance.warning('Could not hash $path', error);
      return null;
    }
  }

  @override
  Future<int> cleanTemporaryFiles() async {
    final Directory cache = await _paths.cacheDirectory();
    int freed = 0;
    if (!cache.existsSync()) {
      return 0;
    }
    await for (final FileSystemEntity entity in cache.list(followLinks: false)) {
      try {
        if (entity is File) {
          freed += await entity.length();
        }
        await entity.delete(recursive: true);
      } catch (error) {
        AppLogger.instance.warning('Could not delete ${entity.path}', error);
      }
    }
    return freed;
  }

  @override
  Future<int> deleteDuplicateFiles() async {
    final StorageReport report = await this.report();
    int freed = 0;
    for (final List<StorageFile> group in report.duplicateGroups) {
      for (final StorageFile file in group.skip(1)) {
        try {
          final File target = File(file.path);
          if (target.existsSync()) {
            freed += await target.length();
            await target.delete();
          }
          // The row that pointed at the deleted copy has to go as well, or the
          // library keeps a playable-looking entry with no file behind it.
          await onFileDeleted?.call(file.path);
        } catch (error) {
          AppLogger.instance.warning('Could not delete duplicate ${file.path}', error);
        }
      }
    }
    return freed;
  }

  Future<Directory> backupDirectory() => _paths.backupDirectory();

  Future<String> exportJson(String name, Map<String, Object?> payload) async {
    final Directory dir = await _paths.backupDirectory();
    final File file = File(p.join(dir.path, name));
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(payload));
    return file.path;
  }
}
