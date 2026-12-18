import 'package:flutter/foundation.dart';

import '../../app_services.dart';
import '../../core/localization/app_locale.dart';
import '../../core/utils/logger.dart';
import '../../domain/entities/library_entities.dart';

class StorageProvider extends ChangeNotifier {
  StorageProvider(this._services);

  final AppServices _services;

  StorageReport? _report;
  bool _loading = false;

  StorageReport? get report => _report;

  bool get loading => _loading;

  String? _error;

  String? get error => _error;

  Future<void> refresh() async {
    _loading = true;
    notifyListeners();
    try {
      _report = await _services.storageRepository.report();
      _error = null;
    } catch (error) {
      // Keep the numbers we already had: showing zeros would read as "your disk
      // is empty" instead of "the scan failed".
      _error = AppLocale.t('storage.readFailed');
      AppLogger.instance.error('Storage report failed', error);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<int> cleanTemporary() async {
    final int freed = await _services.storageRepository.cleanTemporaryFiles();
    await refresh();
    return freed;
  }

  Future<int> deleteDuplicates() async {
    final int freed = await _services.storageRepository.deleteDuplicateFiles();
    await refresh();
    return freed;
  }
}
