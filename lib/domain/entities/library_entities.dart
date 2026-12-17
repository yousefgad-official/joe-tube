class WatchHistoryEntry {
  const WatchHistoryEntry({
    required this.id,
    required this.mediaId,
    required this.positionMs,
    required this.durationMs,
    required this.updatedAt,
  });

  final String id;
  final String mediaId;
  final int positionMs;
  final int durationMs;
  final DateTime updatedAt;

  double get progress => durationMs <= 0 ? 0 : (positionMs / durationMs).clamp(0.0, 1.0);

  bool get isFinished => durationMs > 0 && positionMs >= durationMs - 5000;

  WatchHistoryEntry copyWith({int? positionMs, int? durationMs, DateTime? updatedAt}) => WatchHistoryEntry(
        id: id,
        mediaId: mediaId,
        positionMs: positionMs ?? this.positionMs,
        durationMs: durationMs ?? this.durationMs,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}

class Favorite {
  const Favorite({required this.mediaId, required this.addedAt});

  final String mediaId;
  final DateTime addedAt;
}

class LocalFile {
  const LocalFile({
    required this.id,
    required this.path,
    required this.sizeBytes,
    required this.mimeType,
    required this.addedAt,
    this.mediaId,
    this.checksum,
  });

  final String id;
  final String path;
  final int sizeBytes;
  final String mimeType;
  final DateTime addedAt;
  final String? mediaId;
  final String? checksum;
}

class AudioMetadata {
  const AudioMetadata({
    required this.mediaId,
    this.title,
    this.artist,
    this.album,
    this.coverPath,
    this.bitrateKbps,
    this.sampleRate,
    this.channels,
    this.updatedAt,
  });

  final String mediaId;
  final String? title;
  final String? artist;
  final String? album;
  final String? coverPath;
  final int? bitrateKbps;
  final int? sampleRate;
  final int? channels;
  final DateTime? updatedAt;

  AudioMetadata copyWith({
    String? title,
    String? artist,
    String? album,
    String? coverPath,
    int? bitrateKbps,
    int? sampleRate,
    int? channels,
  }) =>
      AudioMetadata(
        mediaId: mediaId,
        title: title ?? this.title,
        artist: artist ?? this.artist,
        album: album ?? this.album,
        coverPath: coverPath ?? this.coverPath,
        bitrateKbps: bitrateKbps ?? this.bitrateKbps,
        sampleRate: sampleRate ?? this.sampleRate,
        channels: channels ?? this.channels,
        updatedAt: DateTime.now(),
      );
}

class SearchHistoryEntry {
  const SearchHistoryEntry({required this.id, required this.query, required this.createdAt});

  final String id;
  final String query;
  final DateTime createdAt;
}

/// Storage figures used by the Storage screen.
class StorageReport {
  const StorageReport({
    required this.videosBytes,
    required this.audioBytes,
    required this.otherBytes,
    required this.cacheBytes,
    required this.freeBytes,
    required this.largestFiles,
    required this.duplicateGroups,
  });

  final int videosBytes;
  final int audioBytes;
  final int otherBytes;
  final int cacheBytes;
  final int freeBytes;
  final List<StorageFile> largestFiles;
  final List<List<StorageFile>> duplicateGroups;

  int get totalBytes => videosBytes + audioBytes + otherBytes + cacheBytes;
}

class StorageFile {
  const StorageFile({required this.path, required this.sizeBytes, required this.checksum});

  final String path;
  final int sizeBytes;
  final String checksum;

  String get name => path.split('/').last;
}
