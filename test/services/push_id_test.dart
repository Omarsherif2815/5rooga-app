import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/services/push_id.dart';

void main() {
  const chars =
      '-0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ_abcdefghijklmnopqrstuvwxyz';

  test('a push id is 20 characters from the push alphabet', () {
    final id = newPushId();
    expect(id, hasLength(20));
    expect(id.split('').every(chars.contains), isTrue);
  });

  test('later ids sort after earlier ones', () {
    var now = DateTime.utc(2026, 11, 15).millisecondsSinceEpoch;
    final generator = PushIdGenerator(random: Random(1), now: () => now);
    final ids = <String>[];
    for (var i = 0; i < 50; i++) {
      ids.add(generator.next());
      now += i.isEven ? 1 : 1000;
    }
    expect([...ids]..sort(), ids);
  });

  test('ids made in the same millisecond are unique and ordered', () {
    final generator = PushIdGenerator(random: Random(2), now: () => 1000);
    final ids = [for (var i = 0; i < 1000; i++) generator.next()];
    expect(ids.toSet(), hasLength(1000));
    expect([...ids]..sort(), ids);
    // The time part is the same; only the random part counts up.
    expect(ids.map((id) => id.substring(0, 8)).toSet(), hasLength(1));
  });

  test('the real generator makes unique ids', () {
    final ids = [for (var i = 0; i < 1000; i++) newPushId()];
    expect(ids.toSet(), hasLength(1000));
  });
}
