enum MediaKind { video, audio }

enum MediaSourceType { localFile, directUrl, hls, dash, userServer, youtube }

extension MediaSourceTypeX on MediaSourceType {
  String get storageKey => name;

  static MediaSourceType fromKey(String? key) {
    for (final MediaSourceType t in MediaSourceType.values) {
      if (t.name == key) {
        return t;
      }
    }
    return MediaSourceType.localFile;
  }

  bool get isNetwork => this != MediaSourceType.localFile;
}

/// A playable item in the user's library. Items never store stream URLs that
/// were extracted from a protected service; `sourceId` is either a local path,
/// a direct media URL the user supplied, or a YouTube video id for official
/// playback.
class MediaItem {
  const MediaItem({
    required this.id,
    required this.title,
    required this.kind,
    required this.sourceType,
    required this.sourceId,
    this.author,
    this.description,
    this.thumbnailUrl,
    this.durationMs,
    this.publishedAt,
    this.createdAt,
    this.updatedAt,
    this.mimeType,
    this.sizeBytes,
    this.isDownloadable = false,
    this.localPath,
    this.httpHeaders = const <String, String>{},
  });

  final String id;
  final String title;
  final MediaKind kind;
  final MediaSourceType sourceType;
  final String sourceId;
  final String? author;
  final String? description;
  final String? thumbnailUrl;
  final int? durationMs;
  final DateTime? publishedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? mimeType;
  final int? sizeBytes;
  final bool isDownloadable;
  final String? localPath;

  /// Headers the stream needs, when the source negotiated them (a YouTube
  /// media URL rejects a bare request). Never stored: they expire with the URL.
  final Map<String, String> httpHeaders;

  bool get isPlayableLocally => localPath != null && localPath!.isNotEmpty;

  bool get canDownload =>
      isDownloadable &&
      sourceType != MediaSourceType.youtube &&
      sourceType != MediaSourceType.localFile;

  Duration get duration => Duration(milliseconds: durationMs ?? 0);

  MediaItem copyWith({
    String? title,
    MediaKind? kind,
    MediaSourceType? sourceType,
    String? sourceId,
    String? author,
    String? description,
    String? thumbnailUrl,
    int? durationMs,
    DateTime? publishedAt,
    DateTime? updatedAt,
    String? mimeType,
    int? sizeBytes,
    bool? isDownloadable,
    String? localPath,
  }) {
    return MediaItem(
      id: id,
      title: title ?? this.title,
      kind: kind ?? this.kind,
      sourceType: sourceType ?? this.sourceType,
      sourceId: sourceId ?? this.sourceId,
      author: author ?? this.author,
      description: description ?? this.description,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      durationMs: durationMs ?? this.durationMs,
      publishedAt: publishedAt ?? this.publishedAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      mimeType: mimeType ?? this.mimeType,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      isDownloadable: isDownloadable ?? this.isDownloadable,
      localPath: localPath ?? this.localPath,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'title': title,
        'kind': kind.name,
        'sourceType': sourceType.name,
        'sourceId': sourceId,
        'author': author,
        'description': description,
        'thumbnailUrl': thumbnailUrl,
        'durationMs': durationMs,
        'publishedAt': publishedAt?.toIso8601String(),
        'createdAt': createdAt?.toIso8601String(),
        'updatedAt': updatedAt?.toIso8601String(),
        'mimeType': mimeType,
        'sizeBytes': sizeBytes,
        'isDownloadable': isDownloadable ? 1 : 0,
        'localPath': localPath,
      };

  factory MediaItem.fromJson(Map<String, Object?> json) => MediaItem(
        id: json['id']! as String,
        title: (json['title'] as String?) ?? '',
        kind: (json['kind'] as String?) == 'audio' ? MediaKind.audio : MediaKind.video,
        sourceType: MediaSourceTypeX.fromKey(json['sourceType'] as String?),
        sourceId: (json['sourceId'] as String?) ?? '',
        author: json['author'] as String?,
        description: json['description'] as String?,
        thumbnailUrl: json['thumbnailUrl'] as String?,
        durationMs: (json['durationMs'] as num?)?.toInt(),
        publishedAt: _parse(json['publishedAt']),
        createdAt: _parse(json['createdAt']),
        updatedAt: _parse(json['updatedAt']),
        mimeType: json['mimeType'] as String?,
        sizeBytes: (json['sizeBytes'] as num?)?.toInt(),
        isDownloadable: (json['isDownloadable'] as num?) == 1,
        localPath: json['localPath'] as String?,
      );

  static DateTime? _parse(Object? value) =>
      value is String && value.isNotEmpty ? DateTime.tryParse(value) : null;

  @override
  bool operator ==(Object other) => other is MediaItem && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
