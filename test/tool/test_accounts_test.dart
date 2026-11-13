import 'package:flutter_test/flutter_test.dart';

import '../../tool/test_accounts.dart';

void main() {
  test('without uids it says what to create and how to run it again', () {
    final steps = testAccountSteps();
    expect(steps, contains('username youssef'));
    expect(steps, contains('username sara'));
    expect(steps, contains('nile@5rooga.test'));
    expect(steps, contains('dart run tool/test_accounts.dart <manager uid>'));
    expect(steps, isNot(contains('venueManagers/cafe-nile =')));
  });

  test('with uids it prints the exact database entries', () {
    final steps = testAccountSteps(
      managerUid: 'NileUid1234567890',
      youssefUid: 'YoussefUid12345678',
    );
    expect(steps, contains('users/NileUid1234567890 ='));
    expect(steps, contains('"role": "venueManager"'));
    expect(steps, contains('"venueId": "cafe-nile"'));
    expect(steps, contains('venueManagers/cafe-nile = "NileUid1234567890"'));
    expect(steps, contains('loyalty/YoussefUid12345678/points = 240'));
  });

  test('a pasted value that is not a uid is refused', () {
    expect(
      () => testAccountSteps(managerUid: 'nile@5rooga.test'),
      throwsFormatException,
    );
  });
}
