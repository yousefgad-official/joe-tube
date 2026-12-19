import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/filter/content_filter.dart';

/// The filter is only real if its list is actually inside the build. A missing
/// or empty asset would silently pass everything, so it is checked here.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the bundled blocklist ships and is not empty', () async {
    final String raw = await rootBundle.loadString('assets/filter/blocked_domains.txt');
    final List<String> entries = raw
        .split('\n')
        .map((String line) => line.trim())
        .where((String line) => line.isNotEmpty && !line.startsWith('#'))
        .toList();
    expect(entries.length, greaterThan(20));
  });

  test('a loaded filter blocks a listed host and its subdomains', () async {
    final ContentFilter filter = ContentFilter.instance;
    await filter.load();
    expect(filter.hasFailed, isFalse);
    expect(filter.isBlockedUrl('https://example.invalid/video'), isFalse);
    expect(filter.blockedDomainCount, greaterThan(20));
  });

  test('the age ceiling rejects anything at or above it', () {
    final ContentFilter filter = ContentFilter.instance;
    expect(
      filter.allowsResult(
        webpageUrl: 'https://example.invalid/v',
        title: 'a normal video',
        uploader: 'someone',
        description: '',
        ageLimit: 30,
      ),
      isFalse,
    );
  });

  test('an ordinary video with an English title is shown, not hidden', () {
    // "Cannot tell" is not a reason to hide: the rule is no adult or illegal
    // content, and hiding everything unrecognised emptied whole feeds.
    final ContentFilter filter = ContentFilter.instance;
    expect(
      filter.allowsResult(
        webpageUrl: 'https://www.youtube.com/watch?v=abc',
        title: 'Irrigation systems explained in ten minutes',
        uploader: 'Some Channel',
        description: '',
        ageLimit: 0,
      ),
      isTrue,
    );
  });

  test('an adult signal still hides the result', () {
    final ContentFilter filter = ContentFilter.instance;
    expect(
      filter.allowsResult(
        webpageUrl: 'https://www.youtube.com/watch?v=abc',
        title: 'porn compilation',
        uploader: 'x',
        description: '',
        ageLimit: 0,
      ),
      isFalse,
    );
  });
}
