import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/app.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/screens/rewards/rewards_screen.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/services.dart';
import 'package:rooga/services/users_api.dart';
import 'package:rooga/theme/app_theme.dart';
import 'package:rooga/widgets/flip_digits.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

const dbUrl = 'https://rooga-test.firebaseio.com';
final now = DateTime(2026, 11, 15, 20);

final session = Session(
  uid: 'uid-sara',
  email: 'sara@5rooga.test',
  idToken: 'tok',
  refreshToken: 'refresh',
  expiresAt: now.add(const Duration(hours: 1)),
);

http.Response json(Object? body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);

/// Sara's database: [history] at `pointsHistory/uid-sara`. While
/// [offline] says true, the history can't be read.
MockClient database({Object? history, bool Function()? offline}) =>
    MockClient((request) async {
      final path = request.url.path.replaceAll(RegExp(r'^/|\.json$'), '');
      if (path == 'pointsHistory/uid-sara' && (offline?.call() ?? false)) {
        throw http.ClientException('offline');
      }
      return json(switch (path) {
        'users/uid-sara' => {
          'name': 'Sara Hassan',
          'email': 'sara@5rooga.test',
          'role': 'member',
          'username': 'sara',
        },
        'loyalty/uid-sara' => {'points': 76},
        'pointsHistory/uid-sara' => history,
        _ => null,
      });
    });

/// The balance, shown in flip-board digits.
Finder flip(String points) =>
    find.byWidgetPredicate((w) => w is FlipDigits && w.text == points);

void main() {
  group('demo', () {
    testWidgets('shows the balance and the history', (tester) async {
      await pumpRoute(tester, Routes.rewards);

      expect(find.text('REWARDS'), findsOneWidget);
      expect(flip('240'), findsOneWidget);
      expect(find.text('20 EGP OFF READY'), findsOneWidget);
      expect(find.text('60 more points for the next 10 EGP'), findsOneWidget);
      expect(find.text('Movie night'), findsOneWidget);
      expect(find.text('−200'), findsOneWidget);
      expect(find.text('+264'), findsOneWidget);
      expect(find.text('+176'), findsOneWidget);
      // Never colour alone: each row says what happened.
      expect(find.textContaining('Used · '), findsOneWidget);
      expect(find.textContaining('Earned · '), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('tapping the points card on Home opens Rewards', (
      tester,
    ) async {
      await pumpRoute(tester, Routes.home);
      await tester.tap(find.text('240 PTS'));
      await tester.pumpAndSettle();

      expect(find.byType(RewardsScreen), findsOneWidget);
      expect(find.text('Brunch by the Nile'), findsOneWidget);
    });
  });

  group('live', () {
    Future<void> pumpLive(WidgetTester tester, MockClient client) async {
      usePhoneScreen(tester);
      SharedPreferences.setMockInitialValues({
        AuthProvider.prefsKey: jsonEncode(session.toJson()),
      });
      final dbApi = DbApi(baseUrl: dbUrl, client: client);
      final services = Services(
        db: dbApi,
        auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
        users: UsersApi(dbApi),
      );
      final auth = AuthProvider(services, clock: FixedClock(now));
      addTearDown(auth.dispose);
      await tester.runAsync(auth.restore);
      await tester.pumpWidget(
        AppProviders(
          services: services,
          auth: auth,
          clock: FixedClock(now),
          child: MaterialApp(theme: AppTheme.dark, home: const RewardsScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('reads pointsHistory, newest first', (tester) async {
      await pumpLive(
        tester,
        database(
          history: {
            'r1e': {'points': 76, 'label': 'Friday dinner', 'at': '2026-11-06'},
            'r2u': {'points': -100, 'label': 'Padel', 'at': '2026-11-12'},
          },
        ),
      );

      expect(flip('76'), findsOneWidget, reason: 'the balance');
      final padel = tester.getTopLeft(find.text('Padel')).dy;
      final dinner = tester.getTopLeft(find.text('Friday dinner')).dy;
      expect(padel, lessThan(dinner));
      expect(find.text('−100'), findsOneWidget);
      expect(find.text('+76'), findsOneWidget);
    });

    testWidgets('empty state', (tester) async {
      await pumpLive(tester, database());

      expect(
        find.text('No points yet. Pay your share online to start earning.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('error state with Retry', (tester) async {
      var offline = true;
      await pumpLive(
        tester,
        database(
          offline: () => offline,
          history: {
            'a': {'points': 76, 'label': 'Friday dinner', 'at': '2026-11-06'},
          },
        ),
      );
      expect(
        find.text("Couldn't load your points history. Check your connection."),
        findsOneWidget,
      );

      offline = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Friday dinner'), findsOneWidget);
    });
  });
}
