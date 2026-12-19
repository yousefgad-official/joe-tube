import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../app_services.dart';
import '../../core/utils/logger.dart';
import '../../data/platform/app_installer.dart';
import '../../data/update/update_service.dart';

enum UpdateStage { idle, checking, upToDate, available, downloading, ready, installing, failed }

/// Drives the app's own update: a daily check, a download the user agreed to,
/// a sha256 check against the release's own file, then the system installer.
class UpdateProvider extends ChangeNotifier {
  UpdateProvider(this._services, {UpdateService? service, AppInstaller? installer})
      : _service = service ?? UpdateService(),
        _installer = installer ?? AppInstaller();

  final AppServices _services;
  final UpdateService _service;
  final AppInstaller _installer;

  UpdateStage _stage = UpdateStage.idle;
  AppRelease? _release;
  double _progress = 0;
  String? _error;
  String? _installMessage;
  File? _file;

  /// Set before the notifier goes away. Every method here waits on the
  /// network or the database, and a notification after dispose throws: the
  /// screen that was listening is gone, and the caller may be a background
  /// check nobody is waiting for.
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// The one way this class tells the screen something changed.
  void _notify() {
    if (_disposed) {
      return;
    }
    notifyListeners();
  }

  UpdateStage get stage => _stage;
  AppRelease? get release => _release;
  double get progress => _progress;
  String? get error => _error;
  String? get installMessage => _installMessage;

  /// The daily check: at most once every 24 hours, and never while the user is
  /// in the middle of something else. A failure is silent here; only an explicit
  /// "check for update" shows the reason.
  Future<void> checkIfDue() async {
    try {
      final settings = await _services.settingsRepository.load();
      final String? last = settings.lastUpdateCheckAt;
      if (last != null) {
        final DateTime? at = DateTime.tryParse(last);
        if (at != null && DateTime.now().difference(at) < const Duration(hours: 24)) {
          return;
        }
      }
      await check(manual: false);
    } catch (error) {
      AppLogger.instance.warning('Daily update check skipped: $error');
    }
  }

  Future<void> check({bool manual = true}) async {
    _stage = UpdateStage.checking;
    _error = null;
    _installMessage = null;
    if (manual) {
      _notify();
    }
    final UpdateCheck result = await _service.check();
    try {
      final settings = await _services.settingsRepository.load();
      await _services.settingsRepository.save(
        settings.copyWith(lastUpdateCheckAt: DateTime.now().toIso8601String()),
      );
    } catch (_) {
      // The timestamp is a nicety; a failure here must not hide the answer.
    }
    if (result.hasError) {
      _stage = UpdateStage.failed;
      _error = result.error;
    } else if (result.hasUpdate && result.release!.isBlocked) {
      // The release says this version must not be installed. Say so rather than
      // offering it, and never on the automatic path.
      _stage = UpdateStage.upToDate;
    } else if (result.hasUpdate && !manual && result.release!.isTooFresh) {
      // A release published hours ago has not been tried by anyone yet. The
      // automatic check waits a day; an explicit check still offers it.
      _stage = UpdateStage.upToDate;
    } else if (result.hasUpdate) {
      _release = result.release;
      _stage = UpdateStage.available;
    } else {
      _stage = UpdateStage.upToDate;
    }
    _notify();
  }

  /// Downloads the APK and verifies it. Returns true when the file is ready.
  Future<bool> download() async {
    final AppRelease? release = _release;
    if (release == null) {
      return false;
    }
    _stage = UpdateStage.downloading;
    _progress = 0;
    _error = null;
    _notify();
    final File? file = await _service.download(
      release,
      onProgress: (double value) {
        _progress = value;
        _notify();
      },
    );
    if (file == null) {
      _stage = UpdateStage.failed;
      _error = 'download_or_hash_failed';
      _notify();
      return false;
    }
    _file = file;
    _stage = UpdateStage.ready;
    _notify();
    return true;
  }

  /// Opens the system installer for the verified file.
  Future<void> install() async {
    final File? file = _file;
    if (file == null) {
      return;
    }
    // The file was checked against the release's own sha256 when it was
    // downloaded; this is the second lock: it has to be signed by the same key
    // as the app already on the phone, or it is not an update of this app.
    final bool android = !Platform.isWindows && !Platform.isLinux && !Platform.isMacOS;
    if (android && !await _installer.sameSignature(file.path)) {
      _installMessage = 'wrong_signature';
      _error = 'wrong_signature';
      _stage = UpdateStage.failed;
      _notify();
      return;
    }
    _stage = UpdateStage.installing;
    _notify();
    _installMessage = await _installer.install(file.path);
    _stage = _installMessage == 'started' ? UpdateStage.installing : UpdateStage.failed;
    if (_installMessage == 'needs_permission') {
      _error = 'needs_permission';
    }
    _notify();
  }

  void reset() {
    _stage = UpdateStage.idle;
    _error = null;
    _installMessage = null;
    _progress = 0;
    _notify();
  }
}
