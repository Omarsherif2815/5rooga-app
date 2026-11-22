import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/users_api.dart';
import 'package:rooga/widgets/edit_profile_sheet.dart';

import '../helpers.dart';

final now = DateTime(2026, 11, 15, 20);

http.Response json(Object? body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

/// Sara's live profile; PATCHes go to [patches] and answer [patchStatus].
UserProvider liveUser(List<http.Request> patches, {int patchStatus = 200}) {
  final client = MockClient((request) async {
    if (request.method == 'PATCH') {
      patches.add(request);
      return json(jsonDecode(request.body), patchStatus);
    }
    return json(switch (request.url.path) {
      '/users/uid-sara.json' => {'name': 'Sara Hassan', 'role': 'member'},
      _ => null,
    });
  });
  final db = DbApi(
    baseUrl: 'https://rooga-test.firebaseio.com',
    client: client,
  );
  return UserProvider(UsersApi(db));
}

Future<void> settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('validateName: required, 2-40 characters, trimmed', () {
    expect(validateName(''), 'Enter your name.');
    expect(validateName('   '), 'Enter your name.');
    expect(validateName(' S '), 'Your name needs at least 2 characters.');
    expect(validateName('x' * 41), 'Your name can have at most 40 characters.');
    expect(validateName('  Sara  '), isNull);
    expect(validateName('x' * 40), isNull);
  });

  test('validatePhone: a required Egyptian mobile (change #31)', () {
    const wrong = 'Use an Egyptian mobile number, e.g. 01012345678.';
    expect(validatePhone(''), 'Enter your mobile number.');
    expect(validatePhone('01012345678'), isNull);
    expect(validatePhone('010 1234 5678'), isNull);
    expect(validatePhone('0155-123-4567'), isNull);
    expect(validatePhone('+20 10 1234 5678'), wrong);
    expect(validatePhone('0101234567'), wrong);
    expect(validatePhone('01312345678'), wrong);
  });

  test('AppUser keeps the details through JSON', () {
    final user = AppUser.fromJson('u1', {
      'name': 'Sara',
      'role': 'member',
      'bio': 'Padel on Fridays',
      'favourites': {'padel': true, 'cafe': true},
    });
    expect(user.bio, 'Padel on Fridays');
    expect(user.favourites, {'padel', 'cafe'});
    expect(user.toJson()['favourites'], {'padel': true, 'cafe': true});
    expect(user.toJson().containsKey('phone'), isFalse);
  });

  test('live: save patches users/{uid} with the trimmed details', () async {
    final patches = <http.Request>[];
    final user = liveUser(patches);
    user.useSession(
      Session(
        uid: 'uid-sara',
        email: 'sara@5rooga.test',
        idToken: 'tok',
        refreshToken: 'refresh',
        expiresAt: now.add(const Duration(hours: 1)),
      ),
    );
    await settle();

    await user.saveDetails(
      name: '  Sara Ali ',
      bio: ' Padel on Fridays ',
      diet: '  ',
      favourites: {'padel'},
    );

    expect(patches, hasLength(1));
    expect(patches.single.url.path, '/users/uid-sara.json');
    expect(jsonDecode(patches.single.body), {
      'name': 'Sara Ali',
      'phone': null,
      'bio': 'Padel on Fridays',
      'diet': null,
      'favourites': {'padel': true},
    });
    expect(user.user.name, 'Sara Ali');
    expect(user.user.favourites, {'padel'});
  });

  test('live: a failed save throws and keeps the old name', () async {
    final user = liveUser([], patchStatus: 401);
    user.useSession(
      Session(
        uid: 'uid-sara',
        email: 'sara@5rooga.test',
        idToken: 'tok',
        refreshToken: 'refresh',
        expiresAt: now.add(const Duration(hours: 1)),
      ),
    );
    await settle();

    await expectLater(
      user.saveDetails(name: 'Sara Ali'),
      throwsA(isA<DbException>()),
    );
    expect(user.user.name, 'Sara Hassan');
  });

  testWidgets('demo: edit the profile on Profile, greeting follows', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.profile, clock: FixedClock(now));

    await tester.tap(find.text('Edit profile'));
    await tester.pumpAndSettle();
    final field = find.widgetWithText(TextFormField, 'Name');
    final sheet = find.byType(BottomSheet);
    expect(
      find.descendant(of: sheet, matching: find.text('@youssef')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('youssef@5rooga.test')),
      findsOneWidget,
    );

    // Validation messages.
    await tester.enterText(field, '   ');
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your name.'), findsOneWidget);

    await tester.enterText(field, 'Y');
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Your name needs at least 2 characters.'), findsOneWidget);

    await tester.enterText(field, '  Yousef Adel ');
    await tester.tap(find.text('PADEL COURT'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Dietary notes'),
      'No pork',
    );
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Profile saved.'), findsOneWidget);
    expect(find.text('YOUSEF ADEL'), findsOneWidget);

    await tester.tap(find.text('HOME'));
    await tester.pumpAndSettle();
    expect(find.text('YOUSEF'), findsOneWidget);
  });
}
