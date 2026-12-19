import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/core/utils/empty_states.dart';

/// An empty list is not always "nothing yet": sometimes every result was
/// refused by the content filter, and saying "nothing here" hides that.
void main() {
  test('a filtered list says the filter refused it', () {
    expect(emptyFeedMessageKey(filteredOut: true, searching: false), 'home.filteredEmpty');
    expect(emptyFeedMessageKey(filteredOut: true, searching: true), 'search.filteredEmpty');
  });

  test('a genuinely empty list keeps the plain sentence', () {
    expect(emptyFeedMessageKey(filteredOut: false, searching: false), 'common.empty');
    expect(emptyFeedMessageKey(filteredOut: false, searching: true), 'common.empty');
  });
}
