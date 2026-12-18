import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/filter/content_filter.dart';

/// The filter is the app's promise. If its list cannot be read, nothing passes.
void main() {
  test('a filter that could not load blocks instead of allowing', () {
    final ContentFilter filter = ContentFilter.instance;
    // A filter with no rules loaded is the state after a failed load.
    filter.debugMarkFailed();

    expect(
      filter.blocksContent(
        webpageUrl: 'https://example.test/v',
        title: 'anything',
        uploader: '',
        description: '',
        ageLimit: 0,
      ),
      isTrue,
    );
  });
}
