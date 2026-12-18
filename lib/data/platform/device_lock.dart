import 'dart:io';

import 'package:flutter/services.dart';

/// The phone's own lock, used as the key to the vault.
///
/// The app never sees the PIN or the fingerprint: the system shows its own
/// confirm screen and answers yes or no. A phone with no lock at all cannot be
/// asked, so the vault opens instead of locking the owner out.
class DeviceLock {
  /// [android] lets a test describe the phone it is standing in for: on a
  /// desktop test runner the real platform is not Android, and every check
  /// would answer before it was asked.
  const DeviceLock({bool? android}) : _android = android;

  final bool? _android;

  bool get _isAndroid => _android ?? Platform.isAndroid;

  static const MethodChannel _channel = MethodChannel('joetube/lock');

  Future<bool> isAvailable() async {
    if (!_isAndroid) {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>('available') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// True when the user proved it is them, or when the phone has no lock at all.
  ///
  /// A failed or unanswered check is *not* a yes: a vault that opens whenever
  /// the check breaks is not a vault. Only [isAvailable] being false, which
  /// means the phone has nothing to ask for, opens it without a prompt.
  Future<bool> authenticate() async {
    if (!_isAndroid) {
      return true;
    }
    if (!await isAvailable()) {
      return true;
    }
    try {
      final bool? answer = await _channel.invokeMethod<bool>('authenticate');
      return answer ?? false;
    } catch (_) {
      return false;
    }
  }
}
