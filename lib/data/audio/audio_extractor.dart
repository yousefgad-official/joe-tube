import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../core/utils/logger.dart';

enum AudioTargetFormat { mp3, m4a, aac, wav, flac, opus }

extension AudioTargetFormatX on AudioTargetFormat {
  String get extension => name;

  String get mimeType => switch (this) {
        AudioTargetFormat.mp3 => 'audio/mpeg',
        AudioTargetFormat.m4a => 'audio/mp4',
        AudioTargetFormat.aac => 'audio/aac',
        AudioTargetFormat.wav => 'audio/wav',
        AudioTargetFormat.flac => 'audio/flac',
        AudioTargetFormat.opus => 'audio/opus',
      };

  /// Lossy formats accept a bitrate; lossless ones ignore it.
  bool get supportsBitrate => this == AudioTargetFormat.mp3 || this == AudioTargetFormat.m4a ||
      this == AudioTargetFormat.aac || this == AudioTargetFormat.opus;
}

class ExtractionCapability {
  const ExtractionCapability({
    required this.available,
    required this.engine,
    required this.formats,
    this.note,
  });

  final bool available;
  final String engine;
  final List<AudioTargetFormat> formats;
  final String? note;

  static const ExtractionCapability unavailable = ExtractionCapability(
    available: false,
    engine: 'none',
    formats: <AudioTargetFormat>[],
    note: 'No audio engine on this device.',
  );
}

class AudioExtractionException implements Exception {
  const AudioExtractionException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Picks a free file name in [directory] so converting a second video called
/// `clip.mp4` cannot overwrite the audio made from the first one.
String freeAudioPath(Directory directory, String baseName, String extension) {
  String candidate = p.join(directory.path, '$baseName.$extension');
  int n = 2;
  while (File(candidate).existsSync()) {
    candidate = p.join(directory.path, '$baseName ($n).$extension');
    n++;
  }
  return candidate;
}

/// Converts a local (or downloaded) video into an audio file.
///
/// Android uses the platform MediaExtractor/MediaMuxer channel, which can remux
/// the existing AAC track into M4A without re-encoding. Windows and Linux call
/// an FFmpeg binary when one is present. Both paths report honestly when they
/// cannot do the requested format.
abstract class AudioExtractor {
  Future<ExtractionCapability> capability();

  Future<File> extract({
    required File source,
    required AudioTargetFormat format,
    required Directory outputDirectory,
    int? bitrateKbps,
    int? sampleRate,
  });

  static AudioExtractor create() {
    if (Platform.isAndroid) {
      return AndroidAudioExtractor();
    }
    return FfmpegAudioExtractor();
  }
}

class AndroidAudioExtractor implements AudioExtractor {
  static const MethodChannel _channel = MethodChannel('joetube/audio_extract');

  @override
  Future<ExtractionCapability> capability() async {
    try {
      final Map<Object?, Object?>? result =
          await _channel.invokeMethod<Map<Object?, Object?>>('capabilities');
      final List<Object?> raw = (result?['formats'] as List<Object?>?) ?? <Object?>[];
      final List<AudioTargetFormat> formats = raw
          .whereType<String>()
          .map((String name) => AudioTargetFormat.values.firstWhere(
                (AudioTargetFormat f) => f.name == name,
                orElse: () => AudioTargetFormat.m4a,
              ))
          .toList(growable: false);
      return ExtractionCapability(
        available: formats.isNotEmpty,
        engine: (result?['engine'] as String?) ?? 'android-media-muxer',
        formats: formats,
        note: (result?['note'] as String?),
      );
    } on PlatformException catch (error) {
      AppLogger.instance.warning('Audio extractor unavailable', error);
      return ExtractionCapability.unavailable;
    } on MissingPluginException {
      return ExtractionCapability.unavailable;
    }
  }

  @override
  Future<File> extract({
    required File source,
    required AudioTargetFormat format,
    required Directory outputDirectory,
    int? bitrateKbps,
    int? sampleRate,
  }) async {
    final String targetPath = freeAudioPath(
      outputDirectory,
      p.basenameWithoutExtension(source.path),
      format.extension,
    );
    final String? result = await _channel.invokeMethod<String>('extractAudio', <String, Object?>{
      'input': source.path,
      'output': targetPath,
      'format': format.name,
      'bitrateKbps': bitrateKbps,
      'sampleRate': sampleRate,
    });
    if (result == null || !File(result).existsSync()) {
      throw const AudioExtractionException('The platform extractor produced no file.');
    }
    return File(result);
  }
}

class FfmpegAudioExtractor implements AudioExtractor {
  FfmpegAudioExtractor({this.ffmpegOverride});

  final String? ffmpegOverride;

  String? _resolved;

  Future<String?> _resolveFfmpeg() async {
    if (_resolved != null) {
      return _resolved;
    }
    final List<String> candidates = <String>[
      if (ffmpegOverride != null) ffmpegOverride!,
      if (Platform.isWindows)
        p.join(File(Platform.resolvedExecutable).parent.path, 'ffmpeg.exe'),
      if (Platform.isWindows) p.join(File(Platform.resolvedExecutable).parent.path, 'data', 'ffmpeg.exe'),
      'ffmpeg',
    ];
    for (final String candidate in candidates) {
      try {
        final ProcessResult result = await Process.run(candidate, <String>['-version']);
        if (result.exitCode == 0) {
          _resolved = candidate;
          return candidate;
        }
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  @override
  Future<ExtractionCapability> capability() async {
    final String? ffmpeg = await _resolveFfmpeg();
    if (ffmpeg == null) {
      return const ExtractionCapability(
        available: false,
        engine: 'none',
        formats: <AudioTargetFormat>[],
        note: 'FFmpeg was not found next to the app or on PATH. Install it to convert to MP3, FLAC, WAV or OPUS.',
      );
    }
    return ExtractionCapability(
      available: true,
      engine: 'ffmpeg',
      formats: AudioTargetFormat.values,
      note: 'FFmpeg at $ffmpeg',
    );
  }

  @override
  Future<File> extract({
    required File source,
    required AudioTargetFormat format,
    required Directory outputDirectory,
    int? bitrateKbps,
    int? sampleRate,
  }) async {
    final String? ffmpeg = await _resolveFfmpeg();
    if (ffmpeg == null) {
      throw const AudioExtractionException('FFmpeg is not installed.');
    }
    final String targetPath = freeAudioPath(
      outputDirectory,
      p.basenameWithoutExtension(source.path),
      format.extension,
    );
    final List<String> args = <String>['-i', source.path, '-vn'];
    if (bitrateKbps != null && format.supportsBitrate) {
      args.addAll(<String>['-b:a', '${bitrateKbps}k']);
    }
    if (sampleRate != null) {
      args.addAll(<String>['-ar', '$sampleRate']);
    }
    if (format == AudioTargetFormat.mp3) {
      args.addAll(<String>['-codec:a', 'libmp3lame']);
    } else if (format == AudioTargetFormat.opus) {
      args.addAll(<String>['-codec:a', 'libopus']);
    }
    args.add(targetPath);
    final ProcessResult result = await Process.run(ffmpeg, args);
    if (result.exitCode != 0 || !File(targetPath).existsSync()) {
      throw AudioExtractionException('FFmpeg failed: ${result.stderr}');
    }
    return File(targetPath);
  }
}
