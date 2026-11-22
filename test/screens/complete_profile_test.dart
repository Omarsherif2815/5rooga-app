import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/screens/venue/booking_detail_screen.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/services.dart';
import 'package:rooga/services/users_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

/// Change #31: "Complete your profile" asks members for a mobile, and the
/// venue sees it on the booking with a Call button.
final now = DateTime(2026, 11, 15, 20);
const dbUrl = 'https://rooga-test.firebaseio.com';

http.Response json(Object? body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);

/// Live services (no network): signing in answers as Sara, `users/uid-sara`
/// is [profile], and every PATCH body goes to [patches].
Services liveServices(Object? profile, {List<Object?>? patches}) {
  final client = MockClient((r) async {
    if (r.url.host == 'identitytoolkit.googleapis.com') {
      return json({
        'localId': 'uid-sara',
        'email': 'sara@example.com',
        'idToken': 'id-1',
        'refreshToken': 'refresh-1',
        'expiresIn': '3600',
      });
    }
    if (r.method == 'PATCH') {
      patches?.add(jsonDecode(r.body));
      return json(jsonDecode(r.body));
    }
    return json(profile);
  });
  final db = DbApi(baseUrl: dbUrl, client: client);
  return Services(
    db: db,
    auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
    users: UsersApi(db),
  );
}

Future<AuthProvider> signedIn(Object? profile, {List<Object?>? patches}) async {
  final auth = AuthProvider(
    liveServices(profile, patches: patches),
    clock: FixedClock(now),
  );
  await auth.signIn(email: 'sara@example.com', password: 'secret1');
  return auth;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('AppUser.hasMobile accepts only an Egyptian mobile', () {
    AppUser user(String? phone) =>
        AppUser(id: 'u', name: 'Sara', role: UserRole.member, phone: phone);
    expect(user('01012345678').hasMobile, isTrue);
    expect(user('01512345678').hasMobile, isTrue);
    expect(user(null).hasMobile, isFalse);
    expect(user('+20 10 1234 5678').hasMobile, isFalse);
    expect(user('0101234567').hasMobile, isFalse);
    expect(AppUser.cleanMobile(' 010 1234-5678 '), '01012345678');
  });

  group('needsMobile', () {
    test(
      'a member without a mobile must add one; guards open the page',
      () async {
        final auth = await signedIn({
          'name': 'Sara',
          'role': 'member',
          'username': 'sara',
        });
        expect(auth.needsProfile, isFalse);
        expect(auth.needsMobile, isTrue);
        for (final name in [Routes.home, Routes.profile, Routes.outing]) {
          expect(guardRoute(name, auth), Routes.completeProfile, reason: name);
        }
        expect(nextRouteAfterAuth(auth), Routes.completeProfile);
        auth.dispose();
      },
    );

    test('a member with a mobile, or a manager, goes straight in', () async {
      final member = await signedIn({
        'name': 'Sara',
        'role': 'member',
        'username': 'sara',
        'phone': '01123456789',
      });
      expect(member.needsMobile, isFalse);
      expect(guardRoute(Routes.completeProfile, member), Routes.home);
      member.dispose();

      final manager = await signedIn({
        'name': 'Sara',
        'role': 'venueManager',
        'venueId': 'cafe-nile',
      });
      expect(manager.needsMobile, isFalse);
      expect(guardRoute(Routes.manage, manager), Routes.manage);
      manager.dispose();
    });

    test('saveMobile writes the details and lets the member in', () async {
      final patches = <Object?>[];
      final auth = await signedIn({
        'name': 'Sara',
        'role': 'member',
        'username': 'sara',
      }, patches: patches);
      var notified = 0;
      auth.addListener(() => notified++);

      await auth.saveMobile(
        phone: '01123456789',
        diet: 'Vegetarian',
        favourites: {'padel'},
      );

      expect(patches, [
        {
          'phone': '01123456789',
          'diet': 'Vegetarian',
          'favourites': {'padel': true},
        },
      ]);
      expect(auth.needsMobile, isFalse);
      expect(notified, 1);
      expect(guardRoute(Routes.home, auth), Routes.home);
      auth.dispose();
    });

    test('an older member without a mobile is asked after a restart', () async {
      SharedPreferences.setMockInitialValues({
        AuthProvider.prefsKey: jsonEncode(
          Session(
            uid: 'uid-sara',
            email: 'sara@example.com',
            idToken: 'id-1',
            refreshToken: 'refresh-1',
            expiresAt: now.add(const Duration(minutes: 40)),
          ).toJson(),
        ),
      });
      final auth = AuthProvider(
        liveServices({'name': 'Sara', 'role': 'member', 'username': 'sara'}),
        clock: FixedClock(now),
      );
      await auth.restore();
      expect(auth.needsMobile, isFalse);
      var notified = 0;
      auth.addListener(() => notified++);

      await auth.syncProfile();

      expect(auth.needsMobile, isTrue);
      expect(notified, 1);
      auth.dispose();
    });
  });

  test('guestPhone grants the venue first, then reads the mobile', () async {
    final requests = <String>[];
    final client = MockClient((r) async {
      requests.add('${r.method} ${r.url.path} ${r.body}');
      return json(r.method == 'PUT' ? 'out-1' : '01123456789');
    });
    final users = UsersApi(DbApi(baseUrl: dbUrl, client: client));

    final phone = await users.guestPhone(
      venueId: 'cafe-nile',
      outingId: 'out-1',
      uid: 'uid-sara',
    );

    expect(phone, '01123456789');
    expect(requests, [
      'PUT /venueGuests/cafe-nile/uid-sara.json "out-1"',
      'GET /users/uid-sara/phone.json ',
    ]);
  });

  testWidgets('the booking lists each guest with their mobile and Call', (
    tester,
  ) async {
    final dialled = <Uri>[];
    final original = dialNumber;
    addTearDown(() => dialNumber = original);
    dialNumber = (url) async {
      dialled.add(url);
      return true;
    };

    await pumpRoute(
      tester,
      Routes.manageBooking,
      arguments: FakeData.fridayDinner.id,
    );

    expect(find.text('GUESTS · CALL ON THE DAY'), findsOneWidget);
    expect(find.text(FakeData.phones['sara']!), findsOneWidget);
    expect(find.text(FakeData.phones['ali']!), findsOneWidget);
    expect(find.bySemanticsLabel('Call Sara'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Call Sara'));
    await tester.pumpAndSettle();
    expect(dialled, [Uri(scheme: 'tel', path: FakeData.phones['sara'])]);
  });

  test('the demo user already has a mobile', () {
    expect(UserProvider.demoUser.hasMobile, isTrue);
  });
}
