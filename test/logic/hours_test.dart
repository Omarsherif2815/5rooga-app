import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/hours.dart';

void main() {
  // 13 Nov 2026 is a Friday, 14 Nov a Saturday, 15 Nov a Sunday.
  DateTime fri(int hour, [int minute = 0]) =>
      DateTime(2026, 11, 13, hour, minute);
  DateTime sat(int hour, [int minute = 0]) =>
      DateTime(2026, 11, 14, hour, minute);

  test('a normal day: open from opening time, closed at closing time', () {
    const hours = {'fri': DayHours('09:00', '17:00')};
    expect(isOpenAt(hours, fri(8, 59)), isFalse);
    expect(isOpenAt(hours, fri(9)), isTrue);
    expect(isOpenAt(hours, fri(16, 59)), isTrue);
    expect(isOpenAt(hours, fri(17)), isFalse);
  });

  test('past midnight: open late and early the next morning', () {
    const hours = {'fri': DayHours('18:00', '02:00')};
    expect(isOpenAt(hours, fri(17, 59)), isFalse);
    expect(isOpenAt(hours, fri(23, 30)), isTrue);
    expect(isOpenAt(hours, sat(1, 59)), isTrue);
    expect(isOpenAt(hours, sat(2)), isFalse);
    // Friday's late hours don't open Friday early morning.
    expect(isOpenAt(hours, fri(1)), isFalse);
  });

  test('closing at midnight', () {
    const hours = {'fri': DayHours('07:00', '00:00')};
    expect(isOpenAt(hours, fri(23, 59)), isTrue);
    expect(isOpenAt(hours, sat(0)), isFalse);
  });

  test('a closed day (missing) is closed all day', () {
    const hours = {'sat': DayHours('09:00', '17:00')};
    expect(isOpenAt(hours, fri(12)), isFalse);
    expect(isOpenAt(hours, sat(12)), isTrue);
  });

  test('Sunday night hours carry into Monday', () {
    const hours = {'sun': DayHours('20:00', '03:00')};
    expect(isOpenAt(hours, DateTime(2026, 11, 16, 2)), isTrue);
  });

  test('no hours set means always open', () {
    expect(isOpenAt(null, fri(4)), isTrue);
    expect(isOpenAt(const {}, fri(4)), isTrue);
  });

  test('labels are 12-hour with AM / PM', () {
    expect(const DayHours('18:00', '02:00').label, '6:00 PM – 2:00 AM');
    expect(timeLabel('00:30'), '12:30 AM');
    expect(timeLabel('12:00'), '12:00 PM');
  });

  test('JSON round trip', () {
    final json = const DayHours('09:00', '01:00').toJson();
    expect(json, {'open': '09:00', 'close': '01:00'});
    expect(DayHours.fromJson(json).label, '9:00 AM – 1:00 AM');
  });
}
