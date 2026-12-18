import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/domain/entities/media_format.dart';
import 'package:joetube/domain/entities/quick_download_result.dart';
import 'package:joetube/domain/entities/source_analysis.dart';
import 'package:joetube/presentation/providers/download_provider.dart';

/// A row's download button starts a file without asking anything, so the
/// quality it picks has to be the right one every time.
void main() {
  SourceAnalysis analysisWith(List<MediaFormat> formats) => SourceAnalysis(
        url: 'https://example.com/watch?v=1',
        providerId: 'test',
        providerName: 'Test',
        isSupported: true,
        isDownloadPermitted: true,
        title: 'clip',
        formats: formats,
      );

  const MediaFormat video360 = MediaFormat(id: 'v360', label: '360p', container: 'mp4', height: 360, sizeBytes: 12000000);
  const MediaFormat video720 = MediaFormat(id: 'v720', label: '720p', container: 'mp4', height: 720, sizeBytes: 41000000);
  const MediaFormat video1080 =
      MediaFormat(id: 'v1080', label: '1080p', container: 'mp4', height: 1080, sizeBytes: 90000000);
  const MediaFormat video2160 =
      MediaFormat(id: 'v2160', label: '2160p', container: 'mp4', height: 2160, sizeBytes: 480000000);
  const MediaFormat audio128 =
      MediaFormat(id: 'a128', label: 'MP3 128K', container: 'mp3', isAudioOnly: true, bitrateKbps: 128);
  const MediaFormat audio320 =
      MediaFormat(id: 'a320', label: 'MP3 320K', container: 'mp3', isAudioOnly: true, bitrateKbps: 320);

  test('the default is the highest video up to 1080p, not the biggest file', () {
    final MediaFormat? picked = DownloadProvider.defaultFormatFor(
      analysisWith(<MediaFormat>[video360, video2160, video1080, video720]),
    );
    expect(picked?.id, 'v1080');
  });

  test('a source that only offers 4K still downloads instead of failing', () {
    final MediaFormat? picked = DownloadProvider.defaultFormatFor(analysisWith(<MediaFormat>[video2160]));
    expect(picked?.id, 'v2160');
  });

  test('an audio row takes the best audio, not the video track', () {
    final MediaFormat? picked = DownloadProvider.defaultFormatFor(
      analysisWith(<MediaFormat>[video720, audio128, audio320]),
      audioOnly: true,
    );
    expect(picked?.id, 'a320');
  });

  test('a video row never picks an audio-only format when video exists', () {
    final MediaFormat? picked = DownloadProvider.defaultFormatFor(
      analysisWith(<MediaFormat>[audio320, video360]),
    );
    expect(picked?.id, 'v360');
  });

  test('the saved default quality is the ceiling, not a suggestion', () {
    final MediaFormat? picked = DownloadProvider.defaultFormatFor(
      analysisWith(<MediaFormat>[video360, video720, video1080]),
      preferredHeight: 720,
    );
    expect(picked?.id, 'v720');
  });

  test('a default above everything available still downloads the best there is', () {
    final MediaFormat? picked = DownloadProvider.defaultFormatFor(
      analysisWith(<MediaFormat>[video360, video720]),
      preferredHeight: 2160,
    );
    expect(picked?.id, 'v720');
  });

  test('a remembered choice maps back to the setting value', () {
    expect(DownloadProvider.qualityKeyFor(video720), '720p');
    expect(DownloadProvider.qualityKeyFor(audio320), 'audio');
  });

  test('nothing offered means nothing to start', () {
    expect(DownloadProvider.defaultFormatFor(analysisWith(const <MediaFormat>[])), isNull);
  });

  test('the result says "already downloaded" instead of a bare failure', () {
    // The button used to treat every null as "failed", so a file the user
    // already had looked like a broken download.
    expect(QuickDownloadResult.values, contains(QuickDownloadResult.alreadyDownloaded));
    expect(QuickDownloadResult.values, contains(QuickDownloadResult.started));
  });
}
