enum DownloadStatus { queued, running, paused, merging, completed, failed, canceled }

extension DownloadStatusX on DownloadStatus {
  static DownloadStatus fromKey(String? key) {
    for (final DownloadStatus s in DownloadStatus.values) {
      if (s.name == key) {
        return s;
      }
    }
    return DownloadStatus.queued;
  }

  bool get isActive => this == DownloadStatus.running || this == DownloadStatus.merging;
  bool get isFinished =>
      this == DownloadStatus.completed || this == DownloadStatus.failed || this == DownloadStatus.canceled;
  bool get canResume => this == DownloadStatus.paused || this == DownloadStatus.failed || this == DownloadStatus.queued;
}

/// A persisted download job. Progress survives restarts, and a job that the
/// server allows to resume continues from `bytesDownloaded`.
class DownloadTask {
  const DownloadTask({
    required this.id,
    required this.url,
    required this.title,
    required this.status,
    required this.container,
    this.mediaId,
    this.formatId,
    this.qualityLabel,
    this.filePath,
    this.bytesDownloaded = 0,
    this.totalBytes,
    this.errorMessage,
    this.priority = 0,
    this.retries = 0,
    this.supportsResume = false,
    this.etag,
    this.checksum,
    this.createdAt,
    this.updatedAt,
    this.completedAt,
    this.isAudioOnly = false,
    this.providerId,
    this.speedBps = 0,
    this.sourceLabel,
    this.thumbnailUrl,
    this.publicPath,
  });

  final String id;
  final String url;
  final String title;
  final DownloadStatus status;
  final String container;
  final String? mediaId;
  final String? formatId;
  final String? qualityLabel;
  final String? filePath;
  final int bytesDownloaded;
  final int? totalBytes;
  final String? errorMessage;
  final int priority;
  final int retries;
  final bool supportsResume;
  final String? etag;
  final String? checksum;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? completedAt;
  final bool isAudioOnly;
  final String? providerId;
  final double speedBps;
  final String? sourceLabel;

  /// The video poster, kept so the library row can show it.
  final String? thumbnailUrl;

  /// Where the file also lives outside the app's private folder: a
  /// `content://` MediaStore URI on Android, or a path under the user's own
  /// Downloads folder on desktop. Empty when the copy did not happen, so the
  /// screen never claims a location the file manager cannot open.
  final String? publicPath;

  double get progress {
    final int? total = totalBytes;
    if (total == null || total <= 0) {
      return 0;
    }
    return (bytesDownloaded / total).clamp(0.0, 1.0);
  }

  bool get isIndeterminate => totalBytes == null || totalBytes! <= 0;

  Duration? get remainingTime {
    if (speedBps <= 0 || totalBytes == null) {
      return null;
    }
    final int left = totalBytes! - bytesDownloaded;
    if (left <= 0) {
      return Duration.zero;
    }
    return Duration(seconds: (left / speedBps).round());
  }

  DownloadTask copyWith({
    DownloadStatus? status,
    String? filePath,
    bool clearPath = false,
    int? bytesDownloaded,
    int? totalBytes,
    String? errorMessage,
    bool clearError = false,
    int? retries,
    int? priority,
    String? checksum,
    String? etag,
    bool? supportsResume,
    DateTime? updatedAt,
    DateTime? completedAt,
    double? speedBps,
    String? qualityLabel,
    String? publicPath,
  }) {
    return DownloadTask(
      id: id,
      url: url,
      title: title,
      status: status ?? this.status,
      container: container,
      mediaId: mediaId,
      formatId: formatId,
      qualityLabel: qualityLabel ?? this.qualityLabel,
      filePath: clearPath ? null : (filePath ?? this.filePath),
      bytesDownloaded: bytesDownloaded ?? this.bytesDownloaded,
      totalBytes: totalBytes ?? this.totalBytes,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      priority: priority ?? this.priority,
      retries: retries ?? this.retries,
      supportsResume: supportsResume ?? this.supportsResume,
      etag: etag ?? this.etag,
      checksum: checksum ?? this.checksum,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: completedAt ?? this.completedAt,
      isAudioOnly: isAudioOnly,
      providerId: providerId,
      speedBps: speedBps ?? this.speedBps,
      sourceLabel: sourceLabel,
      thumbnailUrl: thumbnailUrl,
      publicPath: publicPath ?? this.publicPath,
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'url': url,
        'title': title,
        'status': status.name,
        'container': container,
        'media_id': mediaId,
        'format_id': formatId,
        'quality_label': qualityLabel,
        'file_path': filePath,
        'bytes_downloaded': bytesDownloaded,
        'total_bytes': totalBytes,
        'error_message': errorMessage,
        'priority': priority,
        'retries': retries,
        'supports_resume': supportsResume ? 1 : 0,
        'etag': etag,
        'checksum': checksum,
        'created_at': createdAt?.toIso8601String(),
        'updated_at': (updatedAt ?? DateTime.now()).toIso8601String(),
        'completed_at': completedAt?.toIso8601String(),
        'is_audio_only': isAudioOnly ? 1 : 0,
        'provider_id': providerId,
        'source_label': sourceLabel,
        'thumbnail_url': thumbnailUrl,
        'public_path': publicPath,
      };

  factory DownloadTask.fromMap(Map<String, Object?> map) => DownloadTask(
        id: map['id']! as String,
        url: (map['url'] as String?) ?? '',
        title: (map['title'] as String?) ?? '',
        status: DownloadStatusX.fromKey(map['status'] as String?),
        container: (map['container'] as String?) ?? 'mp4',
        mediaId: map['media_id'] as String?,
        formatId: map['format_id'] as String?,
        qualityLabel: map['quality_label'] as String?,
        filePath: map['file_path'] as String?,
        bytesDownloaded: (map['bytes_downloaded'] as num?)?.toInt() ?? 0,
        totalBytes: (map['total_bytes'] as num?)?.toInt(),
        errorMessage: map['error_message'] as String?,
        priority: (map['priority'] as num?)?.toInt() ?? 0,
        retries: (map['retries'] as num?)?.toInt() ?? 0,
        supportsResume: (map['supports_resume'] as num?) == 1,
        etag: map['etag'] as String?,
        checksum: map['checksum'] as String?,
        createdAt: DateTime.tryParse((map['created_at'] as String?) ?? ''),
        updatedAt: DateTime.tryParse((map['updated_at'] as String?) ?? ''),
        completedAt: DateTime.tryParse((map['completed_at'] as String?) ?? ''),
        isAudioOnly: (map['is_audio_only'] as num?) == 1,
        providerId: map['provider_id'] as String?,
        sourceLabel: map['source_label'] as String?,
        thumbnailUrl: map['thumbnail_url'] as String?,
        publicPath: map['public_path'] as String?,
      );
}
