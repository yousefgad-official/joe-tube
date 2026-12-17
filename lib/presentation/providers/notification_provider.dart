import 'package:flutter/foundation.dart';

import '../../app_services.dart';
import '../../data/platform/notification_service.dart';

class NotificationProvider extends ChangeNotifier {
  NotificationProvider(this._services);

  final AppServices _services;

  List<AppNotification> get notifications => _services.notificationService.notifications;

  bool get hasUnread => notifications.isNotEmpty;

  void refresh() => notifyListeners();

  void clear() {
    _services.notificationService.clear();
    notifyListeners();
  }
}
