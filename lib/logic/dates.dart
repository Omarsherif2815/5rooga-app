/// Small date helpers (English for now; swap for the intl package when
/// Arabic is added).
abstract final class Dates {
  /// Monday first, like DateTime.weekday - 1.
  static const weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// "Thursday".
  static String weekday(DateTime date) => weekdays[date.weekday - 1];

  /// "Thu".
  static String weekdayShort(DateTime date) => weekday(date).substring(0, 3);

  /// "Nov".
  static String monthShort(DateTime date) => _months[date.month - 1];

  /// "Thu 12 Nov".
  static String short(DateTime date) =>
      '${weekdayShort(date)} ${date.day} ${monthShort(date)}';

  /// "8:00 PM", "12:05 AM".
  static String time(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour < 12 ? 'AM' : 'PM';
    return '$hour:$minute $period';
  }

  /// "Thursday, 8:00 PM".
  static String weekdayAndTime(DateTime date) =>
      '${weekday(date)}, ${time(date)}';
}

/// "Good morning" (before 12), "Good afternoon" (before 17),
/// otherwise "Good evening".
String greetingFor(DateTime time) {
  if (time.hour < 12) return 'Good morning';
  if (time.hour < 17) return 'Good afternoon';
  return 'Good evening';
}
