import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/dates.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/router.dart';

import '../helpers.dart';

/// Working hours (#13): the manager edits them, Explore shows them, and
/// New outing won't book a place that is closed at the chosen time.
void main() {
  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).first);
    await tester.pumpAndSettle();
  }

  /// A day in the manager's hours grid, read as "Saturday, 12:00 PM – …".
  Finder day(String name) => find.bySemanticsLabel(RegExp('^$name, '));

  Future<void> tapDay(WidgetTester tester, String name) async {
    await tester.ensureVisible(day(name));
    await tester.pumpAndSettle();
    await tester.tap(day(name));
    await tester.pumpAndSettle();
  }

  Finder hours(String label) => find.bySemanticsLabel(RegExp(', $label\$'));

  testWidgets('the manager closes Saturdays', (tester) async {
    final venues = VenuesProvider(null, null, null, null);
    await pumpRoute(tester, Routes.manageSettings, venues: venues);

    expect(find.text('WORKING HOURS'), findsOneWidget);
    expect(hours('12:00 PM – 1:00 AM'), findsNWidgets(7));

    await tapDay(tester, 'Saturday');
    expect(find.text('Opens'), findsOneWidget);
    expect(find.text('The next morning'), findsOneWidget);
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(find.text('Opens'), findsNothing);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Closed'), findsOneWidget);
    expect(hours('Closed'), findsOneWidget);
    expect(hours('12:00 PM – 1:00 AM'), findsNWidgets(6));
    expect(venues.byId(managedVenueId).hours!['sat'], isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no hours yet: the first edit keeps the other days open', (
    tester,
  ) async {
    const venue = Venue(
      id: managedVenueId,
      name: 'Café Nile',
      area: 'Zamalek',
      kind: VenueKind.cafe,
    );
    final venues = VenuesProvider([venue]);
    await pumpRoute(tester, Routes.manageSettings, venues: venues);
    expect(find.text('Not set'), findsNWidgets(7));

    await tapDay(tester, 'Monday');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(venues.byId(managedVenueId).hours, hasLength(7));
    expect(hours('12:00 PM – 12:00 AM'), findsNWidgets(7));
  });

  testWidgets('closing every day is refused (no hours means always open)', (
    tester,
  ) async {
    final venues = VenuesProvider(null, null, null, null);
    await pumpRoute(tester, Routes.manageSettings, venues: venues);
    tester.view.physicalSize = const Size(390 * 3, 3000 * 3);
    await tester.pumpAndSettle();

    for (final name in Dates.weekdays) {
      await tapDay(tester, name);
      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    expect(find.text('Keep at least one day open.'), findsOneWidget);
    expect(venues.byId(managedVenueId).hours, hasLength(1));
  });

  testWidgets('Explore shows the hours and whether the place is open', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.venue, arguments: 'cafe-nile');
    tester.view.physicalSize = const Size(390 * 3, 3000 * 3);
    await tester.pumpAndSettle();

    expect(find.text('WORKING HOURS'), findsOneWidget);
    expect(find.text('Monday'), findsOneWidget);
    expect(find.text('12:00 PM – 1:00 AM'), findsNWidgets(7));
    final status =
        find.text('OPEN NOW').evaluate().length +
        find.text('CLOSED').evaluate().length;
    expect(status, 1);
  });

  testWidgets('New outing: a place closed at that time can\'t be booked', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.newOuting);
    // Tall enough that the whole form is built at once.
    tester.view.physicalSize = const Size(390 * 3, 3000 * 3);
    await tester.enterText(find.byType(TextField), 'Breakfast');
    await tester.pumpAndSettle();
    await tapText(tester, 'Café Nile');
    await tapText(tester, 'Sara');
    expect(find.text('Create and invite 1'), findsOneWidget);

    // Pick a day, then 8:00 AM (the picker starts at 8:00 PM).
    await tapText(tester, 'Pick a day');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AM'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // Café Nile opens at noon; the padel court opens at 7 AM.
    expect(find.text('Café Nile is closed then'), findsOneWidget);
    expect(find.textContaining('Closed then'), findsNWidgets(5));
    await tapText(tester, 'Café Nile');
    await tapText(tester, 'Zamalek Smash Padel');
    expect(find.text('Create and invite 1'), findsOneWidget);
  });
}
