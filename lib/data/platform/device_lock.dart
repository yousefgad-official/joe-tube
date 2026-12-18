import 'dart:io';

import 'package:flutter/services.dart';

/// The phone's own lock, used as the key to the vault.
///
/// The app never sees the PIN or the fingerprint: the system shows its own
/// confirm screen and answers yes or no. A phone with no lock at all cannot be
/// asked, so the vault opens instead of locking the owner out.
class DeviceLock {
  const DeviceLock();

  static const MethodChannel _channel = MethodChannel('joetube/lock');

  Future<bool> isAvailable() async {
    if (!Platform.isAndroid) {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>('available') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// True when the user proved it is them, or when there is nothing to prove.
  Future<bool> authenticate() async {
    if (!Platform.isAndroid) {
      return true;
    }
    try {
      return await _channel.invokeMethod<bool>('authenticate') ?? true;
    } catch (_) {
      return true;
    }
  }
}
