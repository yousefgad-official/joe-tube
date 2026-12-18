import 'package:flutter/services.dart';

/// The phone's own battery numbers, for the battery screen.
///
/// Only values the platform really reports are shown: when a value is missing it
/// comes back as null and the screen says so instead of printing a zero.
class BatteryService {
  BatteryService({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('joetube/battery');

  final MethodChannel _channel;

  Future<BatteryState?> state() async {
    try {
      final Map<String, Object?>? raw = await _channel.invokeMapMethod<String, Object?>('state');
      if (raw == null) {
        return null;
      }
      return BatteryState(
        level: (raw['level'] as num?)?.toInt(),
        charging: raw['charging'] == true,
        temperatureC: (raw['temperature'] as num?)?.toDouble(),
        voltageV: (raw['voltage'] as num?)?.toDouble(),
        currentMa: (raw['currentMa'] as num?)?.toDouble(),
        healthy: raw['healthy'] == true,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

class BatteryState {
  const BatteryState({
    this.level,
    this.charging = false,
    this.temperatureC,
    this.voltageV,
    this.currentMa,
    this.healthy = false,
  });

  final int? level;
  final bool charging;
  final double? temperatureC;
  final double? voltageV;
  final double? currentMa;
  final bool healthy;
}
