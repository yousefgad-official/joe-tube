import 'dart:io';

import 'package:flutter/services.dart';

/// What the system says about reading the user's media files.
enum StoragePermissionState {
  granted,
  denied,
  permanentlyDenied,
  unknown;

  bool get isGranted => this == StoragePermissionState.granted;

  /// Denied and permanently denied both stop a scan; unknown does not, because
  /// it is what a desktop build or a missing plugin answers, and blocking there
  /// would break importing files on Windows.
  bool get blocksAccess =>
      this == StoragePermissionState.denied || this == StoragePermissionState.permanentlyDenied;

  static StoragePermissionState fromNative(String? raw) {
    switch (raw) {
      case 'granted':
        return StoragePermissionState.granted;
      case 'denied':
        return StoragePermissionState.denied;
      case 'permanently_denied':
        return StoragePermissionState.permanentlyDenied;
      default:
        return StoragePermissionState.unknown;
    }
  }
}

/// Reading the user's videos and audio.
///
/// Android 13 and later ask for READ_MEDIA_VIDEO / READ_MEDIA_AUDIO, Android 12
/// and below for READ_EXTERNAL_STORAGE. The platform side picks the right set
/// from the SDK level, so the app never has to branch on the Android version.
class StoragePermissionService {
  StoragePermissionService({MethodChannel? channel, bool Function()? isAndroid})
      : _channel = channel ?? const MethodChannel('joetube/storage'),
        _isAndroid = isAndroid ?? (() => Platform.isAndroid);

  final MethodChannel _channel;
  final bool Function() _isAndroid;

  Future<StoragePermissionState> state() async {
    if (!_isAndroid()) {
      return StoragePermissionState.granted;
    }
    return _read('permissionState');
  }

  Future<StoragePermissionState> request() async {
    if (!_isAndroid()) {
      return StoragePermissionState.granted;
    }
    return _read('requestPermission');
  }

  Future<void> openSettings() async {
    if (!_isAndroid()) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('openAppSettings');
    } on PlatformException {
      // Nothing else to try; the user can still open Settings by hand.
    } on MissingPluginException {
      // Desktop and tests.
    }
  }

  Future<StoragePermissionState> _read(String method) async {
    try {
      final String? raw = await _channel.invokeMethod<String>(method);
      return StoragePermissionState.fromNative(raw);
    } on PlatformException {
      return StoragePermissionState.unknown;
    } on MissingPluginException {
      return StoragePermissionState.unknown;
    }
  }
}
