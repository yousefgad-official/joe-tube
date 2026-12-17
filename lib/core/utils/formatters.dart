import 'package:intl/intl.dart';

/// Human readable formatting helpers shared by every screen.
class Formatters {
  const Formatters._();

  static String bytes(int? value) {
    if (value == null || value < 0) {
      return '--';
    }
    if (value < 1024) {
      return '$value B';
    }
    const List<String> units = <String>['KB', 'MB', 'GB', 'TB'];
    double size = value / 1024;
    int unit = 0;
    while (size >= 1024 && unit < units.length - 1) {
      size /= 1024;
      unit++;
    }
    return '${size.toStringAsFixed(size >= 100 ? 0 : 1)} ${units[unit]}';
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
    final bool arabic = localeName.startsWith('ar');
    if (diff.inMinutes < 1) {
      return arabic ? 'الآن' : 'just now';
    }
    if (diff.inHours < 1) {
      final int m = diff.inMinutes;
      return arabic ? 'قبل $m دقيقة' : '$m min ago';
    }
    if (diff.inDays < 1) {
      final int h = diff.inHours;
      return arabic ? 'قبل $h ساعة' : '$h h ago';
    }
    if (diff.inDays < 30) {
      final int d = diff.inDays;
      return arabic ? 'قبل $d يوم' : '$d d ago';
    }
    return date(value, localeName);
  }

  static String percent(double value) => '${(value * 100).clamp(0, 100).toStringAsFixed(0)}%';
}
