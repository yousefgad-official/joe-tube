import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/domain/entities/media_item.dart';
import 'package:joetube/domain/playback_queue.dart';

MediaItem item(String id) => MediaItem(
      id: id,
      title: 'Item $id',
      kind: MediaKind.video,
      sourceType: MediaSourceType.localFile,
      sourceId: '/tmp/$id.mp4',
    );

void main() {
  group('PlaybackQueue', () {
    test('starts empty and returns null for navigation', () {
      final PlaybackQueue queue = PlaybackQueue();
      expect(queue.isEmpty, isTrue);
      expect(queue.current, isNull);
      expect(queue.next(), isNull);
      expect(queue.previous(), isNull);
    });

    test('next walks forward and stops at the end when repeat is off', () {
      final PlaybackQueue queue = PlaybackQueue(items: <MediaItem>[item('a'), item('b')]);
      expect(queue.current?.id, 'a');
      expect(queue.next()?.id, 'b');
      expect(queue.next(), isNull);
      expect(queue.current?.id, 'b');
    });

    test('repeat all wraps around', () {
      final PlaybackQueue queue = PlaybackQueue(
        items: <MediaItem>[item('a'), item('b')],
        repeatMode: RepeatMode.all,
      );
      queue.next();
      expect(queue.next()?.id, 'a');
    });

    test('repeat one keeps the same item', () {
      final PlaybackQueue queue = PlaybackQueue(
        items: <MediaItem>[item('a'), item('b')],
        repeatMode: RepeatMode.one,
      );
      expect(queue.next()?.id, 'a');
      expect(queue.current?.id, 'a');
    });

    test('cycleRepeat goes off -> all -> one -> off', () {
      final PlaybackQueue queue = PlaybackQueue(items: <MediaItem>[item('a')]);
      expect(queue.cycleRepeat(), 'all');
      expect(queue.cycleRepeat(), 'one');
      expect(queue.cycleRepeat(), 'off');
    });

    test('addNext inserts after the current item', () {
      final PlaybackQueue queue = PlaybackQueue(items: <MediaItem>[item('a'), item('b')]);
      queue.addNext(item('x'));
      expect(queue.items.map((MediaItem m) => m.id).toList(), <String>['a', 'x', 'b']);
      expect(queue.next()?.id, 'x');
    });

    test('removeAt keeps the index valid', () {
      final PlaybackQueue queue = PlaybackQueue(items: <MediaItem>[item('a'), item('b'), item('c')]);
      queue.jumpTo(2);
      queue.removeAt(2);
      expect(queue.items.length, 2);
      expect(queue.current?.id, 'b');
    });

    test('jumpToMedia finds the item by id', () {
      final PlaybackQueue queue = PlaybackQueue(items: <MediaItem>[item('a'), item('b')]);
      expect(queue.jumpToMedia('b')?.id, 'b');
      expect(queue.jumpToMedia('missing'), isNull);
    });

    test('replace resets the queue', () {
      final PlaybackQueue queue = PlaybackQueue(items: <MediaItem>[item('a')]);
      queue.replace(<MediaItem>[item('x'), item('y')], index: 1);
      expect(queue.current?.id, 'y');
    });
  });

  test('the end of the queue leaves the current track in place', () {
    final PlaybackQueue queue = PlaybackQueue()
      ..replace(<MediaItem>[item('a'), item('b')], index: 1);

    expect(queue.next(), isNull);
    expect(queue.current?.id, 'b', reason: 'a finished track stays loaded');
  });
}
