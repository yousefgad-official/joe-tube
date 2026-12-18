import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/data/audio/audio_extractor.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('audio_path'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('the first conversion keeps the plain name', () {
    expect(freeAudioPath(dir, 'clip', 'm4a'), '${dir.path}/clip.m4a');
  });

  test('a second video with the same name does not overwrite the first', () {
    File('${dir.path}/clip.m4a').writeAsStringSync('first');

    final String second = freeAudioPath(dir, 'clip', 'm4a');

    expect(second, isNot('${dir.path}/clip.m4a'));
    expect(File('${dir.path}/clip.m4a').readAsStringSync(), 'first');
  });

  test('the counter keeps climbing past the taken names', () {
    File('${dir.path}/clip.m4a').writeAsStringSync('1');
    File('${dir.path}/clip (2).m4a').writeAsStringSync('2');

    expect(freeAudioPath(dir, 'clip', 'm4a'), '${dir.path}/clip (3).m4a');
  });
}
