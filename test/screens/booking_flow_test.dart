import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/services/fake_data.dart';

import '../fixtures/outings.dart';
import '../helpers.dart';

void main() {
  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  /// Opens [route] on top of the current page, as a tap elsewhere would.
  Future<void> open(WidgetTester tester, String route, Object? id) async {
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .pushNamed(route, arguments: id);
    await tester.pumpAndSettle();
  }

  FilledButton filledButton(WidgetTester tester, String label) =>
      tester.widget<FilledButton>(
        find.ancestor(
          of: find.text(label).last,
          matching: find.byType(FilledButton),
        ),
      );

  testWidgets('the venue accepts with a table: on to the deposits', (
    tester,
  ) async {
    final outings = OutingsProvider(demoOutingsWith(lunchRequest()));
    await pumpRoute(
      tester,
      Routes.manageBooking,
      arguments: lunchId,
      outings: outings,
    );

    expect(find.text('NEW REQUEST'), findsOneWidget, reason: 'the chip');
    // The table label is typed on the page, then Accept booking.
    await tester.enterText(find.byType(TextField), '  table 4 ');
    await tapText(tester, 'Accept booking');

    expect(find.text('Booking accepted.'), findsOneWidget);
    expect(find.text('NEW REQUEST'), findsNothing);
    final lunch = outings.byId(lunchId);
    // Café Nile takes a deposit: paying opens only now (#20).
    expect(lunch.status, OutingStatus.deposits);
    expect(lunch.tableLabel, 'table 4');
    expect(find.text('TEAM LUNCH · TABLE 4'), findsOneWidget);

    // What the members see: the deposits, now that the venue said yes.
    await open(tester, Routes.outing, lunchId);
    expect(
      find.textContaining('Café Nile accepted the booking'),
      findsOneWidget,
    );
    expect(find.text('Pay my deposit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nothing to pay while the venue has not answered', (
    tester,
  ) async {
    final outings = OutingsProvider(demoOutingsWith(lunchRequest()));
    await pumpRoute(
      tester,
      Routes.outing,
      arguments: lunchId,
      outings: outings,
    );
    expect(find.text('Waiting for Café Nile'), findsOneWidget);
    expect(find.text('Pay my deposit'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the venue rejects with a reason: members see it', (
    tester,
  ) async {
    final outings = OutingsProvider(
      demoOutingsWith(lunchRequest(organizerId: 'sara')),
    );
    await pumpRoute(
      tester,
      Routes.manageBooking,
      arguments: lunchId,
      outings: outings,
    );

    await tapText(tester, 'Reject');
    expect(find.text('Booking turned down.'), findsNothing);
    // A reason is required.
    expect(filledButton(tester, 'Reject booking').onPressed, isNull);
    // The sheet's reason field (the page has the table label field).
    final reason = find.byType(TextField).last;
    await tester.enterText(reason, '   ');
    await tester.pump();
    expect(filledButton(tester, 'Reject booking').onPressed, isNull);
    await tester.enterText(reason, 'We are fully booked that night');
    await tester.pump();
    expect(filledButton(tester, 'Reject booking').onPressed, isNotNull);
    await tapText(tester, 'Reject booking');

    expect(find.text('Booking turned down.'), findsOneWidget);
    expect(find.text('You turned this booking down'), findsOneWidget);
    expect(
      find.text('Your reason: We are fully booked that night'),
      findsOneWidget,
    );
    expect(find.text('NOT ACCEPTED'), findsOneWidget);
    expect(outings.byId(lunchId).status, OutingStatus.rejected);

    // Youssef is a member here (Sara organises): he sees the reason but
    // can't ask again.
    await open(tester, Routes.outing, lunchId);
    expect(find.text("Café Nile can't take you"), findsOneWidget);
    expect(find.text('“We are fully booked that night”'), findsOneWidget);
    expect(
      find.text('Sara can change the plan and ask again.'),
      findsOneWidget,
    );
    expect(find.text('Ask again'), findsNothing);
    // The outing's own status chip, in the header.
    expect(find.text('NOT ACCEPTED'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a cancelled request: the venue just sees it is cancelled', (
    tester,
  ) async {
    final outings = OutingsProvider(
      demoOutingsWith(lunchRequest(status: OutingStatus.cancelled)),
    );
    await pumpRoute(
      tester,
      Routes.manageBooking,
      arguments: lunchId,
      outings: outings,
    );
    expect(find.text('This outing was cancelled'), findsOneWidget);
    expect(find.text('Accept booking'), findsNothing);
    expect(find.text('Reject'), findsNothing);
  });

  testWidgets('the organizer asks again from the Needs you to-do', (
    tester,
  ) async {
    final outings = OutingsProvider(
      demoOutingsWith(
        lunchRequest(
          status: OutingStatus.rejected,
          rejectReason: 'Closed for a private event',
        ),
      ),
    );
    await pumpRoute(tester, Routes.home, outings: outings);

    expect(find.text("Café Nile can't take you: ask again"), findsOneWidget);
    expect(find.text('They said: Closed for a private event'), findsOneWidget);
    await tapText(tester, "Café Nile can't take you: ask again");

    expect(find.text("Café Nile can't take you"), findsOneWidget);
    expect(find.text('“Closed for a private event”'), findsOneWidget);
    expect(
      find.text('Ask Café Nile again, or cancel the outing.'),
      findsOneWidget,
    );
    await tapText(tester, 'Ask again');

    expect(find.text('Asked Café Nile again.'), findsOneWidget);
    expect(find.text('Waiting for Café Nile'), findsOneWidget);
    expect(
      find.text('Waiting for Café Nile to accept the booking.'),
      findsOneWidget,
    );
    final lunch = outings.byId(lunchId);
    expect(lunch.status, OutingStatus.pendingVenue);
    expect(lunch.rejectReason, isNull);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text("Café Nile can't take you: ask again"), findsNothing);
  });

  testWidgets('cancelling an outing hides it from Home', (tester) async {
    final outings = OutingsProvider();
    await pumpRoute(tester, Routes.home, outings: outings);

    // Padel doubles is in Upcoming, further down Home.
    await tester.scrollUntilVisible(
      find.text('Padel doubles'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tapText(tester, 'Padel doubles');
    await tester.tap(find.byTooltip('Edit outing'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Cancel outing');
    expect(find.text('Cancel Padel doubles?'), findsOneWidget);

    // "Keep it" changes nothing.
    await tapText(tester, 'Keep it');
    expect(outings.byId('padel-doubles').status, OutingStatus.confirmed);

    await tapText(tester, 'Cancel outing');
    await tapText(tester, 'Cancel outing');
    expect(find.text('Padel doubles is cancelled.'), findsOneWidget);
    expect(find.text('This outing was cancelled'), findsOneWidget);
    expect(find.text('You cancelled it. Nothing more to do.'), findsOneWidget);
    expect(find.byTooltip('Edit outing'), findsNothing);
    expect(outings.byId('padel-doubles').status, OutingStatus.cancelled);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Padel doubles'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelling an outing hides its to-dos from Home', (
    tester,
  ) async {
    final outings = OutingsProvider(
      demoOutingsWith(lunchRequest(status: OutingStatus.rejected)),
    );
    await pumpRoute(tester, Routes.home, outings: outings);
    expect(find.text("Café Nile can't take you: ask again"), findsOneWidget);

    await tapText(tester, "Café Nile can't take you: ask again");
    await tester.tap(find.byTooltip('Edit outing'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Cancel outing');
    await tapText(tester, 'Cancel outing');
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text("Café Nile can't take you: ask again"), findsNothing);
    expect(outings.todos.where((t) => t.outingId == lunchId), isEmpty);
  });

  testWidgets('no "Cancel outing" once the bill is closed', (tester) async {
    final outings = OutingsProvider(
      demoOutingsWith(lunchRequest(status: OutingStatus.billClosed)),
    );
    await pumpRoute(
      tester,
      Routes.outing,
      arguments: lunchId,
      outings: outings,
    );
    await tester.tap(find.byTooltip('Edit outing'));
    await tester.pumpAndSettle();
    expect(find.text('Save changes'), findsOneWidget);
    expect(find.text('Cancel outing'), findsNothing);
  });

  testWidgets('Edit outing: a time when the place is closed is refused', (
    tester,
  ) async {
    final outings = OutingsProvider(demoOutingsWith(lunchRequest()));
    await pumpRoute(
      tester,
      Routes.outing,
      arguments: lunchId,
      outings: outings,
    );
    await tester.tap(find.byTooltip('Edit outing'));
    await tester.pumpAndSettle();

    // 1:00 PM becomes 1:00 AM; Café Nile closes at 1:00 AM.
    await tester.tap(find.text('Thu 19 Nov · 1:00 PM'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AM'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(
      find.text('Café Nile is closed then. Pick another time.'),
      findsOneWidget,
    );
    final save = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Save changes'),
    );
    expect(save.onPressed, isNull);
  });

  testWidgets('waiting for the venue: members see who they wait for', (
    tester,
  ) async {
    final outings = OutingsProvider(demoOutingsWith(lunchRequest()));
    await pumpRoute(
      tester,
      Routes.outing,
      arguments: lunchId,
      outings: outings,
    );

    expect(find.text('Waiting for Café Nile'), findsOneWidget);
    expect(
      find.text('Waiting for Café Nile to accept the booking.'),
      findsOneWidget,
    );
    expect(find.text('Confirm booking'), findsNothing);
  });

  test('FakeData.outings is unchanged', () {
    expect(FakeData.outings.map((o) => o.id), [
      'friday-dinner',
      'padel-doubles',
      'escape-room',
      'bowling-night',
    ]);
  });
}
