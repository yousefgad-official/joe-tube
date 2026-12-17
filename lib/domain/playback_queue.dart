import 'entities/media_item.dart';

enum RepeatMode { off, all, one }

/// Pure queue logic, kept out of the widget layer so it can be unit tested.
class PlaybackQueue {
  PlaybackQueue({
    List<MediaItem> items = const <MediaItem>[],
    int index = 0,
    this.repeatMode = RepeatMode.off,
    this.shuffle = false,
  })  : _items = List<MediaItem>.from(items),
        _index = index;

  final List<MediaItem> _items;
  int _index;
  RepeatMode repeatMode;
  bool shuffle;

  List<MediaItem> get items => List<MediaItem>.unmodifiable(_items);

  int get index => _index;

  bool get isEmpty => _items.isEmpty;

  MediaItem? get current => _items.isEmpty ? null : _items[_index.clamp(0, _items.length - 1)];

  void replace(List<MediaItem> items, {int index = 0}) {
    _items
      ..clear()
      ..addAll(items);
    _index = items.isEmpty ? 0 : index.clamp(0, items.length - 1);
  }

  void addNext(MediaItem item) {
    if (_items.isEmpty) {
      _items.add(item);
      _index = 0;
      return;
    }
    _items.insert((_index + 1).clamp(0, _items.length), item);
  }

  void append(MediaItem item) {
    _items.add(item);
    if (_items.length == 1) {
      _index = 0;
    }
  }

  void removeAt(int position) {
    if (position < 0 || position >= _items.length) {
      return;
    }
    _items.removeAt(position);
    if (_index >= _items.length) {
      _index = _items.isEmpty ? 0 : _items.length - 1;
    }
  }

  bool get hasNext => _items.isNotEmpty && (_index < _items.length - 1 || repeatMode == RepeatMode.all);

  MediaItem? next() {
    if (_items.isEmpty) {
      return null;
    }
    if (repeatMode == RepeatMode.one) {
      return current;
    }
    if (_index < _items.length - 1) {
      _index++;
      return current;
    }
    if (repeatMode == RepeatMode.all) {
      _index = 0;
      return current;
    }
    return null;
  }

  MediaItem? previous() {
    if (_items.isEmpty) {
      return null;
    }
    if (_index > 0) {
      _index--;
      return current;
    }
    if (repeatMode == RepeatMode.all) {
      _index = _items.length - 1;
      return current;
    }
    return null;
  }

  MediaItem? jumpTo(int position) {
    if (position < 0 || position >= _items.length) {
      return null;
    }
    _index = position;
    return current;
  }

  MediaItem? jumpToMedia(String mediaId) {
    final int position = _items.indexWhere((MediaItem item) => item.id == mediaId);
    return position < 0 ? null : jumpTo(position);
  }

  String cycleRepeat() {
    repeatMode = switch (repeatMode) {
      RepeatMode.off => RepeatMode.all,
      RepeatMode.all => RepeatMode.one,
      RepeatMode.one => RepeatMode.off,
    };
    return repeatMode.name;
  }

  bool toggleShuffle() {
    shuffle = !shuffle;
    return shuffle;
  }
}
