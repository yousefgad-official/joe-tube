import 'package:flutter/foundation.dart';

import '../../app_services.dart';
import '../../data/platform/notification_service.dart';

class NotificationProvider extends ChangeNotifier {
  NotificationProvider(this._services);

  final AppServices _services;

  List<AppNotification> get notifications => _services.notificationService.notifications;

  int _seenThrough = 0;

  /// A download that finished stays unread until the bell is opened, so the dot
  /// means something after the first notification ever.
  int get unreadCount => notifications.where((AppNotification n) => n.id > _seenThrough).length;

  bool get hasUnread => unreadCount > 0;

  void markAllRead() {
    if (notifications.isEmpty) {
      return;
    }
    final int newest = notifications.map((AppNotification n) => n.id).reduce((int a, int b) => a > b ? a : b);
    if (newest == _seenThrough) {
      return;
    }
    _seenThrough = newest;
    notifyListeners();
  }

  void refresh() => notifyListeners();

  void clear() {
    _services.notificationService.clear();
    notifyListeners();
  }
}
