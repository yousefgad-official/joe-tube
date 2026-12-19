import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/localization/app_localizations.dart';
import 'package:joetube/core/theme/app_theme.dart';
import 'package:joetube/domain/entities/media_format.dart';
import 'package:joetube/domain/entities/source_analysis.dart';
import 'package:joetube/presentation/widgets/quality_picker_sheet.dart';

/// Renders the quality sheet at phone size with the real Cairo font, so the
/// screen can be looked at instead of described.
Future<void> _loadFont() async {
  final FontLoader cairo = FontLoader('Cairo')
    ..addFont(rootBundle.load('assets/fonts/Cairo.ttf'));
  await cairo.load();
  // Cairo carries Arabic and Latin, but the test environment has no system
  // fallback: anything the family does not cover is drawn as boxes unless a
  // second font is loaded under the name Flutter falls back to.
  final File icons = File('${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final FontLoader iconLoader = FontLoader('MaterialIcons')
      ..addFont(Future<ByteData>.value(ByteData.sublistView(icons.readAsBytesSync())));
    await iconLoader.load();
  }
  final File latin = File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf');
  if (latin.existsSync()) {
    final FontLoader fallback = FontLoader('Roboto')
      ..addFont(Future<ByteData>.value(ByteData.sublistView(latin.readAsBytesSync())));
    await fallback.load();
  }
}

MediaFormat video(int height, int sizeMb) => MediaFormat(
      id: 'v$height',
      label: '${height}p',
      container: 'mp4',
      height: height,
      width: (height * 16 / 9).round(),
      fps: 30,
      videoCodec: 'avc1',
      audioCodec: 'mp4a',
      bitrateKbps: height * 2,
      sizeBytes: sizeMb * 1024 * 1024,
      url: 'https://example.test/$height.mp4',
    );

void main() {
  setUpAll(_loadFont);

  // A golden comparison renders with whatever fonts the machine has. On CI the
  // Arabic and Latin fallbacks differ, so the comparison only runs when asked:
  // SHOTS=1 flutter test --update-goldens test/screenshots/...
  const bool shots = bool.fromEnvironment('SHOTS') ||
      false;

  testWidgets('quality sheet with six real formats', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final SourceAnalysis analysis = SourceAnalysis(
      url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
      providerId: 'youtube',
      providerName: 'YouTube',
      isSupported: true,
      isDownloadPermitted: true,
      title: 'القرآن الكريم كاملا بصوت الشيخ مشاري العفاسي',
      author: 'قناة التجويد',
      durationMs: 38357000,
      formats: <MediaFormat>[
        video(1080, 768),
        video(720, 245),
        video(480, 151),
        video(360, 96),
        const MediaFormat(
          id: 'a128',
          label: 'صوت 128k',
          container: 'm4a',
          audioCodec: 'mp4a',
          bitrateKbps: 128,
          sizeBytes: 46 * 1024 * 1024,
          isAudioOnly: true,
          url: 'https://example.test/a.m4a',
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar', 'EG'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<Object>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            // A modal bottom sheet is at most about this tall; the sheet's own
            // list scrolls inside it.
            constraints: const BoxConstraints(maxHeight: 852 * 0.78),
            child: QualityPickerSheet(analysis: analysis, onSelected: (MediaFormat f) {}),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    if (!shots && !Platform.environment.containsKey('SHOTS')) {
      // Renders the screen but compares nothing: this file exists to produce
      // screenshots on demand, not to fail a build on font differences.
      expect(find.byType(QualityPickerSheet), findsOneWidget);
      return;
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/quality_sheet_6.png'),
    );
  });
}
