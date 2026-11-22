import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/app.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/notifications_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/screens/shell/app_shell.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/theme/app_theme.dart';

import '../helpers.dart';

final now = DateTime.utc(2026, 12, 6, 12);

Session sessionFor(String uid, {UserRole role = UserRole.member}) => Session(
  uid: uid,
  email: '$uid@5rooga.test',
  idToken: 'tok',
  refreshToken: 'refresh',
  expiresAt: now.add(const Duration(hours: 1)),
  role: role,
);

/// [uid]'s updates: two after they last opened Notifications (10:00), one
/// before.
Map<String, Object?> database([String uid = 'uid-sara']) => {
  'notifications/$uid': {
    'bookingAccepted_o1': {
      'event': 'bookingAccepted',
      'title': 'Café Nile accepted your booking',
      'body': 'Friday dinner is confirmed.',
      'route': '/outing',
      'outingId': 'o1',
      'at': '2026-12-06T11:00:00.000Z',
    },
    'billClosed_o1': {
      'event': 'billClosed',
      'title': 'The bill for Friday dinner is ready',
      'body': 'Your share is 780 EGP.',
      'route': '/bill',
      'outingId': 'o1',
      'at': '2026-12-06T11:30:00.000Z',
    },
    'invited_o2': {
      'event': 'invited',
      'title': 'Omar invited you to Bowling night',
      'body': '',
      'route': '/outing',
      'outingId': 'o2',
      'at': '2026-12-05T18:00:00.000Z',
    },
  },
  'users/$uid/inboxSeenAt': '2026-12-06T10:00:00.000Z',
};

/// A provider for Sara backed by [db] (a PATCH changes it); every request
/// goes to [requests].
NotificationsProvider provider(
  Map<String, Object?> db,
  List<http.Request> requests, {
  Duration refreshEvery = Duration.zero,
}) {
  final client = MockClient((request) async {
    requests.add(request);
    final path = request.url.path.replaceAll(RegExp(r'^/|\.json$'), '');
    if (request.method == 'PATCH') {
      final values = jsonDecode(request.body) as Map<String, dynamic>;
      for (final entry in values.entries) {
        db['$path/${entry.key}'] = entry.value;
      }
    }
    return http.Response(jsonEncode(db[path]), 200);
  });
  return NotificationsProvider(
    DbApi(baseUrl: 'https://rooga-test.firebaseio.com', client: client),
    refreshEvery,
  );
}

void main() {
  test('a new update shows up without a push (#37)', () async {
    final db = database();
    final notifications = provider(
      db,
      [],
      refreshEvery: const Duration(milliseconds: 50),
    )..useSession(sessionFor('uid-sara'));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(notifications.unreadCount, 2);

    // The backend writes a new update; nobody pushes or opens the screen.
    (db['notifications/uid-sara']! as Map<String, Object?>)['settled_o1'] = {
      'event': 'settled',
      'title': 'Bill settled',
      'body': 'Everyone has paid for Friday dinner.',
      'route': '/bill',
      'outingId': 'o1',
      'at': '2026-12-06T11:45:00.000Z',
    };
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(notifications.unreadCount, 3);
    notifications.dispose();
  });

  test('demo mode has no updates and nothing unread', () async {
    final notifications = NotificationsProvider();
    notifications.useSession(sessionFor('uid-sara'));
    await notifications.markAllRead();

    expect(notifications.items, isEmpty);
    expect(notifications.unreadCount, 0);
  });

  test('counts the updates after inboxSeenAt, newest first', () async {
    final requests = <http.Request>[];
    final notifications = provider(database(), requests)
      ..useSession(sessionFor('uid-sara'));
    await pumpEventQueue();

    expect(notifications.items.map((n) => n.id), [
      'billClosed_o1',
      'bookingAccepted_o1',
      'invited_o2',
    ]);
    expect(notifications.unreadCount, 2);
  });

  test('without inboxSeenAt every update is unread', () async {
    final db = database()..remove('users/uid-sara/inboxSeenAt');
    final notifications = provider(db, [])..useSession(sessionFor('uid-sara'));
    await pumpEventQueue();

    expect(notifications.unreadCount, 3);
  });

  // #24: managers get notifications too (booking requests, cash to confirm).
  test('a venue manager loads their notifications too', () async {
    final notifications = provider(database(), [])
      ..useSession(sessionFor('uid-sara', role: UserRole.venueManager));
    await pumpEventQueue();

    expect(notifications.items, hasLength(3));
    expect(notifications.unreadCount, 2);
  });

  test('markAllRead saves inboxSeenAt once and clears the count', () async {
    final requests = <http.Request>[];
    final notifications = provider(database(), requests)
      ..useSession(sessionFor('uid-sara'));
    await pumpEventQueue();

    await notifications.markAllRead();
    expect(notifications.unreadCount, 0);
    expect(notifications.items.any(notifications.isUnread), isFalse);
    final patches = requests.where((r) => r.method == 'PATCH').toList();
    expect(patches, hasLength(1));
    expect(patches.single.url.path, '/users/uid-sara.json');
    // The newest update's time (the server's clock), not the phone's.
    expect(jsonDecode(patches.single.body), {
      'inboxSeenAt': '2026-12-06T11:30:00.000Z',
    });

    // Nothing new: tapping it again writes nothing.
    await notifications.markAllRead();
    expect(requests.where((r) => r.method == 'PATCH'), hasLength(1));
  });

  test('signing out empties the updates', () async {
    final notifications = provider(database(), [])
      ..useSession(sessionFor('uid-sara'));
    await pumpEventQueue();
    notifications.useSession(null);
    await pumpEventQueue();

    expect(notifications.items, isEmpty);
    expect(notifications.unreadCount, 0);
  });

  // #32: opening the screen keeps the updates unread; "Mark all as read"
  // clears them and the badge.
  testWidgets('the bell opens the updates; Mark all as read clears them', (
    tester,
  ) async {
    usePhoneScreen(tester);
    // The demo session is Youssef's; the provider follows it.
    final requests = <http.Request>[];
    final notifications = provider(database('youssef'), requests);

    await tester.pumpWidget(
      AppProviders(
        notifications: notifications,
        child: MaterialApp(
          theme: AppTheme.dark,
          onGenerateRoute: onGenerateRoute,
          home: const MemberShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The two new updates.
    expect(find.byTooltip('Notifications, 2 unread'), findsOneWidget);

    await tester.tap(find.byTooltip('Notifications, 2 unread'));
    await tester.pumpAndSettle();

    expect(find.text('NOTIFICATIONS'), findsOneWidget);
    expect(find.text('Omar invited you to Bowling night'), findsOneWidget);
    expect(find.text('The bill for Friday dinner is ready'), findsOneWidget);
    // Two under "New" (with a "2 new" count), one under "Earlier".
    expect(find.text('2 NEW'), findsOneWidget);
    expect(find.text('EARLIER'), findsOneWidget);
    expect(requests.where((r) => r.method == 'PATCH'), isEmpty);
    expect(find.text('Send me a test notification'), findsNothing);

    await tester.tap(find.text('Mark all as read'));
    await tester.pumpAndSettle();
    expect(find.text('NEW'), findsNothing);
    expect(find.text('2 NEW'), findsNothing);
    expect(notifications.unreadCount, 0);
    expect(requests.where((r) => r.method == 'PATCH'), hasLength(1));
    final button = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Mark all as read'),
    );
    expect(button.onPressed, isNull);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Notifications'), findsOneWidget);
  });

  testWidgets('an update of an unknown kind shows its title and text', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final db = database('youssef');
    (db['notifications/youssef']! as Map)['n9'] = {
      'event': 'friendRequest',
      'title': 'Sara wants to be friends',
      'body': 'Open Friends to accept.',
      'at': '2026-12-06T12:00:00.000Z',
    };
    final notifications = provider(db, []);

    await tester.pumpWidget(
      AppProviders(
        notifications: notifications,
        child: MaterialApp(
          theme: AppTheme.dark,
          onGenerateRoute: onGenerateRoute,
          initialRoute: Routes.notifications,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sara wants to be friends'), findsOneWidget);
    expect(find.text('Open Friends to accept.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
