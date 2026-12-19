import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../localization/app_localizations.dart';

/// Human readable formatting helpers shared by every screen.
class Formatters {
  const Formatters._();

  static String bytes(int? value) {
    if (value == null || value < 0) {
      return '--';
    }
    // Arabic reads right to left, and a bare "0 B" was drawn as "B0". The
    // left-to-right mark keeps the number before its unit, which is the order
    // the value is read in.
    if (value < 1024) {
      return '\u200e$value B';
    }
    const List<String> units = <String>['KB', 'MB', 'GB', 'TB'];
    double size = value / 1024;
    int unit = 0;
    while (size >= 1024 && unit < units.length - 1) {
      size /= 1024;
      unit++;
    }
    return '\u200e${size.toStringAsFixed(size >= 100 ? 0 : 1)} ${units[unit]}';
  }

  static String speed(double? bytesPerSecond) {
    if (bytesPerSecond == null || bytesPerSecond <= 0) {
      return '--';
    }
    return '${bytes(bytesPerSecond.round())}/s';
  }

  static String duration(Duration value) {
    if (value.inMilliseconds < 0) {
      return '--:--';
    }
    final int hours = value.inHours;
    final int minutes = value.inMinutes.remainder(60);
    final int seconds = value.inSeconds.remainder(60);
    final String mm = minutes.toString().padLeft(hours > 0 ? 2 : 1, '0');
    final String ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$mm:$ss';
    }
    return '$mm:$ss';
  }

  static String durationFromMs(int? milliseconds) {
    if (milliseconds == null) {
      return '--:--';
    }
    return duration(Duration(milliseconds: milliseconds));
  }

  static String remaining(Duration value) {
    if (value.inSeconds <= 0) {
      return '--';
    }
    if (value.inHours > 0) {
      return '${value.inHours}h ${value.inMinutes.remainder(60)}m';
    }
    if (value.inMinutes > 0) {
      return '${value.inMinutes}m ${value.inSeconds.remainder(60)}s';
    }
    return '${value.inSeconds}s';
  }

  static String count(int value) => NumberFormat.decimalPattern().format(value);

  static String date(DateTime value, String localeName) {
    final String pattern = localeName.startsWith('ar') ? 'd MMM y' : 'MMM d, y';
    return DateFormat(pattern, localeName).format(value);
  }

  static String relative(DateTime value, String localeName) {
    final Duration diff = DateTime.now().difference(value);
    // "ar_EG" and "ar" are the same language to the table.
    final String language = localeName.split(RegExp(r'[_-]')).first;
    final AppLocalizations strings = AppLocalizations(Locale(language));
    if (diff.inMinutes < 1) {
      return strings.t('time.now');
    }
    if (diff.inHours < 1) {
      return strings.n('time.minutesAgo', <String, Object>{'count': diff.inMinutes});
    }
    if (diff.inDays < 1) {
      return strings.n('time.hoursAgo', <String, Object>{'count': diff.inHours});
    }
    if (diff.inDays < 30) {
      return strings.n('time.daysAgo', <String, Object>{'count': diff.inDays});
    }
    return date(value, localeName);
  }

  static String percent(double value) => '${(value * 100).clamp(0, 100).toStringAsFixed(0)}%';
}
