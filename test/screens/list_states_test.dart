import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/app.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/db_stream.dart';
import 'package:rooga/services/outings_api.dart';
import 'package:rooga/services/services.dart';
import 'package:rooga/theme/app_theme.dart';

import '../helpers.dart';

/// A live outings service whose list (a member's [index] and [outing],
/// a manager's [bookings]) the test sends by hand. Broadcast, so Retry can
/// listen again. No network.
class _ListApi extends OutingsApi {
  _ListApi()
    : super(
        DbApi(
          baseUrl: 'https://rooga-test.firebaseio.com',
          client: MockClient((_) async => http.Response('null', 200)),
        ),
      );

  final index = StreamController<Set<String>>.broadcast();
  final outing = StreamController<Outing?>.broadcast();
  final bookings = StreamController<List<Outing>>.broadcast();
  var listens = 0;

  @override
  Stream<Set<String>> watchIndex(String uid) {
    listens++;
    return index.stream;
  }

  @override
  Stream<Outing?> watchOuting(String id, {required String currentUserId}) =>
      outing.stream;

  @override
  Stream<List<Outing>> watchBookings(
    String venueId, {
    required String managerUid,
  }) => bookings.stream;
}

/// The demo's AuthProvider, but signed in as Café Nile's manager.
class _ManagerAuth extends AuthProvider {
  _ManagerAuth() : super(const Services.demo());

  @override
  Session? get session => Session(
    uid: 'uid-manager',
    email: 'nile@5rooga.test',
    idToken: '',
    refreshToken: '',
    expiresAt: DateTime(2030),
    role: UserRole.venueManager,
    venueId: 'cafe-nile',
  );
}

/// Opens [route] with live outings, signed in as the demo's Youssef (or
/// as Café Nile's manager). Not `pumpRoute`: its pumpAndSettle would wait
/// out [listTimeout] while the spinner turns.
Future<_ListApi> _open(
  WidgetTester tester,
  String route, {
  ThemeMode mode = ThemeMode.light,
  bool manager = false,
}) async {
  final api = _ListApi();
  usePhoneScreen(tester);
  await tester.pumpWidget(
    AppProviders(
      auth: manager ? _ManagerAuth() : null,
      outings: OutingsProvider(null, api),
      child: MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        onGenerateInitialRoutes: (_) => [
          onGenerateRoute(RouteSettings(name: route)),
        ],
        onGenerateRoute: onGenerateRoute,
      ),
    ),
  );
  await tester.pump(); // the session starts the streams
  await tester.pump(const Duration(seconds: 1)); // fonts, first frame
  return api;
}

void main() {
  group('Home', () {
    testWidgets('spinner, then an error with Retry, then empty', (
      tester,
    ) async {
      final api = await _open(tester, Routes.home, mode: ThemeMode.dark);
      expect(find.bySemanticsLabel('Loading your outings'), findsOneWidget);
      expect(find.textContaining('No outings yet'), findsNothing);

      // Nothing arrives (offline): after a while it says so.
      await tester.pump(OutingsProvider.listTimeout);
      const error = "Couldn't load your outings. Check your connection.";
      await tester.scrollUntilVisible(find.text(error), 200);
      expect(find.text(error), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(api.listens, 2, reason: 'Retry listens again');
      expect(find.text(error), findsNothing);

      api.index.add({});
      await tester.pump();
      expect(
        find.text('No outings yet. Tap "New outing" to plan one.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('outings in the index: spinner until the first one loads', (
      tester,
    ) async {
      final api = await _open(tester, Routes.home);
      api.index.add({'-N1'});
      await tester.pump();
      expect(find.bySemanticsLabel('Loading your outings'), findsOneWidget);
      expect(find.textContaining('No outings yet'), findsNothing);

      api.outing.add(
        Outing.fromJson('-N1', {
          'name': 'Friday dinner',
          'organizerId': 'youssef',
          'status': 'vote',
          'members': {
            'youssef': {'name': 'Youssef', 'colorIndex': 0, 'position': 0},
          },
          'joined': {'youssef': true},
        }, currentUserId: 'youssef'),
      );
      await tester.pump();
      expect(find.bySemanticsLabel('Loading your outings'), findsNothing);
      expect(find.text('Friday dinner'), findsWidgets);
      expect(find.textContaining('No outings yet'), findsNothing);
    });
  });

  group('Inbox', () {
    testWidgets('an empty list says "All done!"', (tester) async {
      final api = await _open(tester, Routes.inbox);
      expect(find.bySemanticsLabel('Loading your inbox'), findsOneWidget);

      api.index.add({});
      await tester.pump();
      expect(find.text('All done!'), findsOneWidget);
    });

    testWidgets('a refused list shows the error with Retry (dark)', (
      tester,
    ) async {
      final api = await _open(tester, Routes.inbox, mode: ThemeMode.dark);
      api.index.addError(const DbReadDenied());
      await tester.pump();

      expect(find.text("Couldn't load your outings."), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Bookings (the manager)', () {
    testWidgets('no bookings: an empty note', (tester) async {
      final api = await _open(tester, Routes.manage, manager: true);
      expect(find.bySemanticsLabel('Loading your bookings'), findsOneWidget);

      api.bookings.add([]);
      await tester.pump();
      expect(find.text('No bookings yet.'), findsOneWidget);
      expect(api.listens, 0, reason: "a manager's list is the bookings");
    });

    testWidgets('a list that never arrives: error with Retry', (tester) async {
      await _open(tester, Routes.manage, manager: true);
      await tester.pump(OutingsProvider.listTimeout);

      expect(
        find.text("Couldn't load your bookings. Check your connection."),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group('Touch targets and labels', () {
    // Not Explore: the guidelines flag the inside of Flutter's own
    // SearchBar (its unlabelled outer tap area and its 23 dp text field),
    // though the whole 56 dp bar is labelled "Search places or areas".
    for (final route in [
      Routes.home,
      Routes.inbox,
      Routes.profile,
      Routes.manage,
      Routes.manageMenu,
      Routes.manageSettings,
    ]) {
      testWidgets('$route: 48 dp targets, every button labelled (dark)', (
        tester,
      ) async {
        await pumpRoute(tester, route, mode: ThemeMode.dark);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      });
    }
  });

  test('the demo never waits for a list', () {
    final demo = OutingsProvider();
    addTearDown(demo.dispose);
    expect(demo.listLoading, isFalse);
    expect(demo.listError, isNull);
    expect(demo.outings, isNot(isEmpty));
    expect(demo.outings.first, isA<Outing>());
  });
}
