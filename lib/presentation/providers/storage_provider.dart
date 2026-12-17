import 'package:flutter/foundation.dart';

import '../../app_services.dart';
import '../../core/utils/logger.dart';
import '../../domain/entities/library_entities.dart';

class StorageProvider extends ChangeNotifier {
  StorageProvider(this._services);

  final AppServices _services;

  StorageReport? _report;
  bool _loading = false;

  StorageReport? get report => _report;

  bool get loading => _loading;

  Future<void> refresh() async {
    _loading = true;
    notifyListeners();
    try {
      _report = await _services.storageRepository.report();
    } catch (error) {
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
