import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// The Settings screen proves a folder is writable before saving it, so a
/// read-only folder fails there instead of on the first download.
Future<bool> canWrite(String path) async {
  try {
    final Directory dir = Directory(path);
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    final File probe = File(p.join(path, '.joetube-write-test'));
    await probe.writeAsString('ok', flush: true);
    await probe.delete();
    return true;
  } catch (_) {
    return false;
  }
}

void main() {
  test('a writable folder passes the probe and leaves nothing behind', () async {
    final Directory dir = Directory.systemTemp.createTempSync('dl_folder');
    expect(await canWrite(dir.path), isTrue);
    expect(File(p.join(dir.path, '.joetube-write-test')).existsSync(), isFalse);
    dir.deleteSync(recursive: true);
  });

  test('a folder that cannot be written is refused', () async {
    // A path under a file, not a directory: creating it always fails.
    final Directory dir = Directory.systemTemp.createTempSync('dl_folder_bad');
    final File blocker = File(p.join(dir.path, 'blocker'))..writeAsStringSync('x');
    expect(await canWrite(p.join(blocker.path, 'sub')), isFalse);
    dir.deleteSync(recursive: true);
  });
}
