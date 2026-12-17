/// One concrete, selectable download option that a source really offers.
class MediaFormat {
  const MediaFormat({
    required this.id,
    required this.label,
    required this.container,
    this.height,
    this.width,
    this.fps,
    this.videoCodec,
    this.audioCodec,
    this.bitrateKbps,
    this.sizeBytes,
    this.url,
    this.isAudioOnly = false,
    this.requiresMerge = false,
    this.note,
  });

  final String id;
  final String label;
  final String container;
  final int? height;
  final int? width;
  final double? fps;
  final String? videoCodec;
  final String? audioCodec;
  final int? bitrateKbps;
  final int? sizeBytes;
  final String? url;
  final bool isAudioOnly;
  final bool requiresMerge;
  final String? note;

  bool get isVideo => !isAudioOnly;

  String get resolutionLabel {
    if (isAudioOnly) {
      return label;
    }
    if (height == null) {
      return label;
    }
    if (height! >= 4320) {
      return '4320p 8K';
    }
    if (height! >= 2160) {
      return '2160p 4K';
    }
    if (height! >= 1440) {
      return '1440p 2K';
    }
    if (height! >= 1080) {
      return '1080p Full HD';
    }
    if (height! >= 720) {
      return '720p HD';
    }
    return '${height}p';
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'label': label,
        'container': container,
        'height': height,
        'width': width,
        'fps': fps,
        'videoCodec': videoCodec,
        'audioCodec': audioCodec,
        'bitrateKbps': bitrateKbps,
        'sizeBytes': sizeBytes,
        'url': url,
        'isAudioOnly': isAudioOnly,
        'requiresMerge': requiresMerge,
        'note': note,
      };

  factory MediaFormat.fromJson(Map<String, Object?> json) => MediaFormat(
        id: json['id']! as String,
        label: (json['label'] as String?) ?? '',
        container: (json['container'] as String?) ?? '',
        height: (json['height'] as num?)?.toInt(),
        width: (json['width'] as num?)?.toInt(),
        fps: (json['fps'] as num?)?.toDouble(),
        videoCodec: json['videoCodec'] as String?,
        audioCodec: json['audioCodec'] as String?,
        bitrateKbps: (json['bitrateKbps'] as num?)?.toInt(),
        sizeBytes: (json['sizeBytes'] as num?)?.toInt(),
        url: json['url'] as String?,
        isAudioOnly: json['isAudioOnly'] == true,
        requiresMerge: json['requiresMerge'] == true,
        note: json['note'] as String?,
      );
}
