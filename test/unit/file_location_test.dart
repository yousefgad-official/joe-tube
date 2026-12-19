import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/utils/file_location.dart';

/// The "where is the file" dialog. A path inside the app's own folder is
/// invisible to the phone's file manager, so the published copy leads, and a
/// missing published copy has to be explained instead of hidden.
void main() {
  test('the published copy leads and the app copy is secondary', () {
    final ({String primary, String? secondary, String? noteKey}) lines = FileLocation.describe(
      publicPath: 'content://media/external/downloads/42',
      localPath: '/data/user/0/com.joetube.joetube/files/Downloads/Videos/HD/a.mp4',
      android: true,
    );

    expect(lines.primary, 'content://media/external/downloads/42');
    expect(lines.secondary, contains('/files/Downloads/Videos/HD/a.mp4'));
    expect(lines.noteKey, isNull);
  });

  test('a path with a doubled separator is shown once', () {
    final ({String primary, String? secondary, String? noteKey}) lines = FileLocation.describe(
      publicPath: '',
      localPath: '/data/user/0/com.joetube.joetube//files/Downloads/a.mp4',
      android: true,
    );

    expect(lines.primary, '/data/user/0/com.joetube.joetube/files/Downloads/a.mp4');
  });

  test('no published copy on Android says the file manager cannot show it', () {
    final ({String primary, String? secondary, String? noteKey}) lines = FileLocation.describe(
      publicPath: '',
      localPath: '/data/user/0/com.joetube.joetube/files/Downloads/a.mp4',
      android: true,
    );

    expect(lines.noteKey, 'downloads.privateFolderNote');
  });

  test('on desktop there is no such note', () {
    final ({String primary, String? secondary, String? noteKey}) lines = FileLocation.describe(
      publicPath: '',
      localPath: r'C:\Users\me\Downloads\JoeTube\a.mp4',
      android: false,
    );

    expect(lines.noteKey, isNull);
  });
}
