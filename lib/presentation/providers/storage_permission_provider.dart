import 'package:flutter/widgets.dart';

import '../../data/platform/storage_permission_service.dart';

/// Keeps the storage permission answer current.
///
/// It re-reads the answer every time the app comes back to the foreground: the
/// user can grant or revoke it in Settings while the app is in the background,
/// and a stale "denied" would keep asking for something already granted.
class StoragePermissionProvider extends ChangeNotifier with WidgetsBindingObserver {
  StoragePermissionProvider(this._service, {bool observeLifecycle = true}) : _observing = observeLifecycle {
    if (_observing) {
      WidgetsBinding.instance.addObserver(this);
    }
  }

  final StoragePermissionService _service;
  final bool _observing;

  StoragePermissionState _state = StoragePermissionState.unknown;
  bool _busy = false;

  StoragePermissionState get state => _state;

  bool get busy => _busy;

  /// True only when the system says no; unknown (desktop, no plugin) is not a
  /// reason to block an import.
  bool get blocked => _state.blocksAccess;

  bool get permanentlyDenied => _state == StoragePermissionState.permanentlyDenied;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refresh();
    }
  }

  Future<void> refresh() async {
    final StoragePermissionState next = await _service.state();
    if (next != _state) {
      _state = next;
      notifyListeners();
    }
  }

  Future<void> request() async {
    if (_busy) {
      return;
    }
    _busy = true;
    notifyListeners();
    try {
      _state = await _service.request();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> openSettings() => _service.openSettings();

  @override
  void dispose() {
    if (_observing) {
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }
}
