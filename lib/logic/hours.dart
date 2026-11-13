import 'dates.dart';

/// A venue's opening and closing time on one day, as "HH:mm" in 24-hour
/// time ("18:00"). When [close] is not after [open] the venue stays open
/// past midnight ("18:00" – "02:00" closes at 2 AM the next morning).
class DayHours {
  const DayHours(this.open, this.close);

  final String open;
  final String close;

  factory DayHours.fromJson(Map<String, dynamic> json) =>
      DayHours(json['open'] as String, json['close'] as String);

  Map<String, dynamic> toJson() => {'open': open, 'close': close};

  bool get overnight => minutesOf(close) <= minutesOf(open);

  /// "6:00 PM – 2:00 AM".
  String get label => '${timeLabel(open)} – ${timeLabel(close)}';
}

/// The keys under `venues/{id}/hours`, Monday first (DateTime.weekday - 1).
const weekdayKeys = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

/// The day's key for [date]: "mon" .. "sun".
String dayKey(DateTime date) => weekdayKeys[date.weekday - 1];

/// Minutes after midnight for "HH:mm" ("18:30" is 1110).
int minutesOf(String hhmm) {
  final parts = hhmm.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

/// "18:00" as "6:00 PM".
String timeLabel(String hhmm) {
  final m = minutesOf(hhmm);
  return Dates.time(DateTime(2000, 1, 1, m ~/ 60, m % 60));
}

/// True when the venue is open at [time].
///
/// [hours] maps a day key to that day's hours; a missing day is closed.
/// Null or empty [hours] means the venue hasn't set its hours, so it is
/// always open. Late hours from the day before count too: with Friday
/// "18:00" – "02:00", Saturday 1:00 AM is open.
bool isOpenAt(Map<String, DayHours>? hours, DateTime time) {
  if (hours == null || hours.isEmpty) return true;
  final now = time.hour * 60 + time.minute;

  final today = hours[dayKey(time)];
  if (today != null) {
    final open = minutesOf(today.open);
    final close = minutesOf(today.close);
    if (today.overnight ? now >= open : now >= open && now < close) {
      return true;
    }
  }

  final yesterday = hours[weekdayKeys[(time.weekday + 5) % 7]];
  return yesterday != null &&
      yesterday.overnight &&
      now < minutesOf(yesterday.close);
}
