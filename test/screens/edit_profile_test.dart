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

  test('live: save patches users/{uid}/name with the trimmed name', () async {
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

    await user.setName('  Sara Ali ');

    expect(patches, hasLength(1));
    expect(patches.single.url.path, '/users/uid-sara.json');
    expect(jsonDecode(patches.single.body), {'name': 'Sara Ali'});
    expect(user.user.name, 'Sara Ali');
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

    await expectLater(user.setName('Sara Ali'), throwsA(isA<DbException>()));
    expect(user.user.name, 'Sara Hassan');
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('demo: edit the name on Profile, greeting follows '
        '(${mode.name})', (tester) async {
      await pumpRoute(
        tester,
        Routes.profile,
        mode: mode,
        clock: FixedClock(now),
      );

      await tester.tap(find.byTooltip('Edit profile'));
      await tester.pumpAndSettle();
      final field = find.byType(TextFormField);
      expect(field, findsOneWidget);

      // Validation messages.
      await tester.enterText(field, '   ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter your name.'), findsOneWidget);

      await tester.enterText(field, 'Y');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        find.text('Your name needs at least 2 characters.'),
        findsOneWidget,
      );

      await tester.enterText(field, '  Yousef Adel ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Name saved.'), findsOneWidget);
      expect(find.text('Yousef Adel'), findsOneWidget);

      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(find.text('Yousef'), findsOneWidget);
    });
  }
}
