// Proves that the Windows build really runs its bundled yt-dlp: the same
// DesktopYtdlp code path the app uses for search, extraction and download.
//
// The CI step downloads yt-dlp.exe and points JOETUBE_YTDLP at it, then runs:
//   flutter test test/ytdlp_windows_smoke_test.dart
//
// On a machine without the binary the whole group is skipped, so the normal
// test run stays green.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/ytdlp/ytdlp_service.dart';

void main() {
  final String binary = Platform.environment['JOETUBE_YTDLP'] ?? '';
  // Without the binary there is nothing to prove: skip instead of failing the
  // whole suite on a runner that never had yt-dlp installed.
  final bool ready = binary.isNotEmpty && File(binary).existsSync();
  final String? skipReason = ready ? null : 'JOETUBE_YTDLP is not set on this runner';

  group('desktop yt-dlp', skip: skipReason, () {
    final YtdlpService service = YtdlpService();

    test('binary is present', () {
      if (!ready) {
        return;
      }
      if (binary.isEmpty) {
        fail('JOETUBE_YTDLP is not set');
      }
      expect(File(binary).existsSync(), isTrue, reason: 'yt-dlp not found at $binary');
      // ignore: avoid_print
      print('YTDLP_SMOKE binary=$binary');
    });

    test('version runs', () async {
      if (!ready) {
        return;
      }
      final String version = await service.version();
      // ignore: avoid_print
      print('YTDLP_SMOKE version=$version');
      expect(version, isNotEmpty);
      expect(version, isNot('unavailable'));
    });

    test('search returns results', () async {
      if (!ready) {
        return;
      }
      final List<YtdlpVideo> videos = await service.search('quran recitation', limit: 3);
      // ignore: avoid_print
      print('YTDLP_SMOKE search=${videos.length} '
          'first=${videos.isEmpty ? '' : videos.first.title}');
      expect(videos, isNotEmpty);
    });

    test('extracts and downloads a direct video', () async {
      if (!ready) {
        return;
      }
      const String url =
          'https://test-videos.co.uk/vids/bigbuckbunny/mp4/h264/360/Big_Buck_Bunny_360_10s_1MB.mp4';
      final YtdlpVideo video = await service.extract(url);
      // ignore: avoid_print
      print('YTDLP_SMOKE extract title=${video.title} stream=${video.streamUrl.isNotEmpty}');
      expect(video.streamUrl, isNotEmpty);

      final Directory dir = await Directory.systemTemp.createTemp('joetube-smoke');
      final YtdlpDownloadResult result = await service.download(url, dir.path);
      // ignore: avoid_print
      print('YTDLP_SMOKE download exit=${result.exitCode} path=${result.path} '
          'public=${result.publicPath}');
      expect(result.exitCode, 0);
      expect(File(result.path).existsSync(), isTrue);
      expect(File(result.path).lengthSync(), greaterThan(100000));
    }, timeout: const Timeout(Duration(minutes: 5)));
  });
}
