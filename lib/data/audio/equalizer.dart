import 'dart:io';

import 'package:just_audio/just_audio.dart';

import '../../core/utils/logger.dart';

/// Five-band equalizer on top of just_audio's AndroidEqualizer effect.
///
/// Android has a real equalizer. Desktop audio in this build does not, and the
/// UI reports that instead of showing sliders that do nothing.
class EqualizerController {
  EqualizerController({AudioPlayer? player, AndroidEqualizer? effect})
      : _player = player,
        _effect = effect;

  static const List<double> frequencies = <double>[60, 230, 910, 3600, 14000];

  final AudioPlayer? _player;
  AndroidEqualizer? _effect;
  bool _enabled = false;

  bool get supported => Platform.isAndroid && _player != null && _effect != null;

  bool get enabled => _enabled;

  Future<void> apply(List<double> gains) async {
    final AndroidEqualizer? effect = _effect;
    if (effect == null) {
      return;
    }
    try {
      final AndroidEqualizerParameters params = await effect.parameters;
      for (int i = 0; i < params.bands.length && i < gains.length; i++) {
        await params.bands[i].setGain(gains[i].clamp(-12.0, 12.0));
      }
      _enabled = true;
    } catch (error) {
      AppLogger.instance.warning('Could not apply equalizer gains', error);
    }
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    await _effect?.setEnabled(value);
  }

  void dispose() {
    _effect = null;
  }
}
