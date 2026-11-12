import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/dates.dart';

void main() {
  final thursdayEvening = DateTime(2026, 11, 12, 20);

  test('short date', () {
    expect(Dates.short(thursdayEvening), 'Thu 12 Nov');
  });

  test('date box parts', () {
    expect(Dates.weekdayShort(thursdayEvening), 'Thu');
    expect(Dates.monthShort(thursdayEvening), 'Nov');
  });

  test('weekday and time', () {
    expect(Dates.weekdayAndTime(thursdayEvening), 'Thursday, 8:00 PM');
  });

  test('12-hour time around noon and midnight', () {
    expect(Dates.time(DateTime(2026, 1, 1, 0, 5)), '12:05 AM');
    expect(Dates.time(DateTime(2026, 1, 1, 12, 30)), '12:30 PM');
    expect(Dates.time(DateTime(2026, 1, 1, 9, 0)), '9:00 AM');
  });

  test('greeting follows the time of day', () {
    expect(greetingFor(DateTime(2026, 1, 1, 6)), 'Good morning');
    expect(greetingFor(DateTime(2026, 1, 1, 11, 59)), 'Good morning');
    expect(greetingFor(DateTime(2026, 1, 1, 12)), 'Good afternoon');
    expect(greetingFor(DateTime(2026, 1, 1, 17)), 'Good evening');
    expect(greetingFor(DateTime(2026, 1, 1, 23)), 'Good evening');
  });
}
