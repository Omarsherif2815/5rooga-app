import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/services/fake_data.dart';

import '../../tool/fresh_database.dart';

void main() {
  final args = [
    for (final (i, v) in managerEmails.keys.indexed) '$v=managerUid0000$i',
  ];

  test('every venue gets its manager, profile, menu and hours', () {
    final db = freshDatabase(parseManagers(args));
    final managers = db['venueManagers']! as Map;
    final users = db['users']! as Map;
    final venues = db['venues']! as Map;
    expect(managers['cafe-nile'], 'managerUid00000');
    expect(users['managerUid00000'], {
      'name': 'Café Nile Manager',
      'email': 'nile@5rooga.test',
      'role': 'venueManager',
      'venueId': 'cafe-nile',
    });
    expect(venues, hasLength(FakeData.venues.length));
    expect(users, hasLength(FakeData.venues.length));
    expect((venues['cafe-nile'] as Map)['hours'], isNotNull);
    expect((db['menus']! as Map).containsKey('cafe-nile'), isTrue);
  });

  test('wrong or missing managers are refused with a clear message', () {
    expect(() => parseManagers(['cafe-nile']), throwsFormatException);
    expect(
      () => parseManagers(['nowhere=managerUid00000']),
      throwsFormatException,
    );
    expect(() => parseManagers(['cafe-nile=short']), throwsFormatException);
    expect(
      () => parseManagers([
        'cafe-nile=managerUid00000',
        'sakia-rooftop=managerUid00000',
      ]),
      throwsFormatException,
    );
    expect(
      () => parseManagers(args.skip(1).toList()),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('cafe-nile'),
        ),
      ),
    );
  });
}
