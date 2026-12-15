import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/logic/split.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/router.dart';

import '../helpers.dart';

void main() {
  Future<void> tapText(WidgetTester tester, String text) async {
    final finder = find.text(text);
    // Long pages (e.g. Venue settings) build only what is on screen.
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        300,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
    }
    await tester.ensureVisible(find.text(text).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).first);
    await tester.pumpAndSettle();
  }

  testWidgets('sign out and in again as the venue, then as a member', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.profile);

    await tapText(tester, 'Sign out');
    await tapText(tester, 'Try the demo as Café Nile');
    expect(find.text('BOOKINGS'), findsWidgets);
    expect(find.text('Café Nile · Zamalek'), findsOneWidget);

    await tapText(tester, 'VENUE');
    await tapText(tester, 'Sign out');
    await tapText(tester, 'Try the demo as Youssef');
    expect(find.text('UPCOMING'), findsOneWidget);
  });

  testWidgets('bookings list shows Friday dinner', (tester) async {
    await pumpRoute(tester, Routes.manage);

    expect(find.text('FRIDAY DINNER'), findsOneWidget);
    expect(find.text('THU'), findsWidgets);
    expect(
      find.text('4 PEOPLE · TABLE 7 · 4 OF 4 ORDERED · 2 OF 4 DEPOSITS PAID'),
      findsOneWidget,
    );
    // Sara chose to pay cash.
    expect(find.text('1 CASH PAYMENT TO CONFIRM'), findsOneWidget);
    expect(
      find.byTooltip('Bookings, 1 cash payment to confirm'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('booking detail: kitchen order, deposits and payments', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.manageBooking, arguments: 'friday-dinner');

    expect(find.text('KITCHEN · TABLE 7'), findsOneWidget);
    expect(find.text('Mixed grill'), findsOneWidget);
    expect(find.text('Food and drinks'), findsOneWidget);
    expect(find.text('2,140 EGP'), findsOneWidget);
    // Venue screens use real names, never "You".
    expect(find.text('You'), findsNothing);

    await tester.scrollUntilVisible(find.text('PAYMENTS'), 200);
    expect(find.text('Birthday · pays 0'), findsOneWidget);
    expect(find.text('908 EGP OF 2,333 EGP RECEIVED'), findsOneWidget);
  });

  testWidgets('the orders board: flipping "Served" updates what is left', (
    tester,
  ) async {
    final outings = OutingsProvider();
    await pumpRoute(
      tester,
      Routes.manageBooking,
      arguments: 'friday-dinner',
      outings: outings,
    );

    expect(find.text('0 OF 11 SERVED'), findsOneWidget);
    expect(find.text('Shared by Sara, Youssef, Omar, Ali'), findsOneWidget);
    expect(find.text('MARK SERVED'), findsNWidgets(11));

    await tester.tap(find.text('MARK SERVED').first);
    await tester.pumpAndSettle();
    expect(find.text('1 OF 11 SERVED'), findsOneWidget);
    expect(find.text('SERVED'), findsOneWidget);
    expect(outings.byId('friday-dinner').served, {'youssef~grill'});
  });

  testWidgets('#40: once the bill is closed the kitchen list is read-only', (
    tester,
  ) async {
    final open = OutingsProvider().byId('friday-dinner');
    final closed = open.copyWith(
      status: OutingStatus.billClosed,
      served: {'youssef~grill'},
      closedBill: ClosedBill.fromSplit(
        splitBill(open.bill),
        closedAt: DateTime.utc(2026, 12, 5),
      ),
    );
    final outings = OutingsProvider([closed]);
    await pumpRoute(
      tester,
      Routes.manageBooking,
      arguments: 'friday-dinner',
      outings: outings,
    );

    expect(find.text('BILL CLOSED'), findsOneWidget);
    expect(find.text('MARK SERVED'), findsNothing);
    expect(find.text('SERVED'), findsOneWidget);
    // The provider ignores a late tap too.
    outings.markServed('friday-dinner', 'youssef~grill', false);
    expect(outings.byId('friday-dinner').served, {'youssef~grill'});
  });

  testWidgets('confirming cash updates the venue and the member\'s bill', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.manageBooking, arguments: 'friday-dinner');

    final confirm = find.bySemanticsLabel('Confirm cash from Sara');
    await tester.scrollUntilVisible(confirm, 200);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.text('Cash from Sara received?'), findsOneWidget);
    await tapText(tester, 'Yes, received');

    expect(find.text('Sara\'s cash payment is confirmed.'), findsOneWidget);
    expect(find.text('PAID IN CASH'), findsOneWidget);
    expect(find.text('1,553 EGP OF 2,333 EGP RECEIVED'), findsOneWidget);
  });

  testWidgets('the member\'s bill shows "Paid in cash" after the venue '
      'confirms', (tester) async {
    final outings = OutingsProvider()..confirmCash('friday-dinner', 'sara');
    await pumpRoute(
      tester,
      Routes.bill,
      arguments: 'friday-dinner',
      outings: outings,
    );

    expect(find.text('PAID IN CASH'), findsOneWidget);
    expect(find.text('Cash · venue to confirm'), findsNothing);
  });

  group('menu editor', () {
    testWidgets('add a dish', (tester) async {
      await pumpRoute(tester, Routes.manageMenu);

      await tapText(tester, 'Add dish');
      expect(find.text('Add a photo'), findsOneWidget);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Om Ali');
      await tester.enterText(fields.at(1), '95');
      await tester.enterText(fields.at(2), 'Warm pastry pudding with nuts.');
      await tester.pumpAndSettle();
      // The section is a dropdown: open it, then pick.
      await tapText(tester, 'Mains');
      await tapText(tester, 'Desserts');
      await tapText(tester, 'VEGETARIAN');
      await tapText(tester, 'Save dish');

      await tester.scrollUntilVisible(
        find.text('OM ALI'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('OM ALI'), findsOneWidget);
    });

    testWidgets('Save stays off until name and price are valid', (
      tester,
    ) async {
      await pumpRoute(tester, Routes.manageMenu);
      await tapText(tester, 'Add dish');

      // The button says what's missing, and stays off until it's fixed.
      FilledButton button(String label) =>
          tester.widget<FilledButton>(find.widgetWithText(FilledButton, label));
      expect(button('Add a name').onPressed, isNull);
      await tester.enterText(find.byType(TextField).at(0), 'Tea');
      await tester.enterText(find.byType(TextField).at(1), '0');
      await tester.pumpAndSettle();
      expect(button('Add a price').onPressed, isNull);
      await tester.enterText(find.byType(TextField).at(1), '40');
      await tester.pumpAndSettle();
      expect(button('Save dish').onPressed, isNotNull);
    });

    test('price changes do not touch orders already placed', () {
      final venues = VenuesProvider();
      final outings = OutingsProvider();

      venues.updateMenuItem(
        managedVenueId,
        const MenuItem(id: 'grill', name: 'Mixed grill', price: Money.egp(999)),
      );

      expect(
        venues.byId(managedVenueId).menuItem('grill').price,
        const Money.egp(999),
      );
      // Friday dinner keeps the price it was ordered at.
      expect(
        outings.byId('friday-dinner').ownOrderTotal('youssef'),
        const Money.egp(380),
      );
    });

    testWidgets('remove a dish, then undo', (tester) async {
      await pumpRoute(tester, Routes.manageMenu);

      await tapText(tester, 'FRIES');
      await tapText(tester, 'Remove dish');
      expect(find.text('Fries removed.'), findsOneWidget);
      expect(find.text('FRIES'), findsNothing);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('FRIES'), findsOneWidget);
    });

    testWidgets('mark a dish sold out from the list', (tester) async {
      await pumpRoute(tester, Routes.manageMenu);

      // Mango juice starts sold out.
      await tester.scrollUntilVisible(
        find.text('MANGO JUICE'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('SOLD OUT TODAY'), findsOneWidget);
      final toggle = find.bySemanticsLabel('Fries available today').last;
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('MANGO JUICE'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('SOLD OUT TODAY'), findsNWidgets(2));
    });
  });

  group('venue settings', () {
    testWidgets('payment before the booking: three options (#28)', (
      tester,
    ) async {
      await pumpRoute(tester, Routes.manageSettings);
      final ctx = tester.element(find.text('RULES FOR GUESTS'));
      Venue nile() => ctx.read<VenuesProvider>().byId('cafe-nile');
      expect(nile().paymentPolicy, PaymentPolicy.deposit);

      await tapText(tester, 'Full');
      expect(nile().paymentPolicy, PaymentPolicy.full);
      expect(nile().policyLabel, 'Pay in full before');
      // The deposit amount only shows for the deposit policy.
      expect(find.text('Deposit per person'), findsNothing);

      await tapText(tester, 'At venue');
      expect(nile().paymentPolicy, PaymentPolicy.none);
      expect(nile().policyLabel, 'Pay at the venue');
      expect(nile().paysBefore, isFalse);
    });

    testWidgets('changes show up for new outings', (tester) async {
      await pumpRoute(tester, Routes.manageSettings);

      // Turn off ordering ahead, and change the deposit.
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tapText(tester, 'Deposit per person');
      await tester.enterText(find.byType(TextField), '150');
      await tester.pumpAndSettle();
      await tapText(tester, 'Save');
      expect(
        find.text('150 EGP. It comes off their share of the bill.'),
        findsOneWidget,
      );

      // A member planning a new outing sees the new rules.
      await tapText(tester, 'Sign out');
      await tapText(tester, 'Try the demo as Youssef');
      await tapText(tester, 'NEW OUTING');
      // Café Nile's row now says the new deposit.
      final rules = find.textContaining('Restaurant · Zamalek');
      await tester.scrollUntilVisible(
        rules,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('150 EGP deposit'), findsWidgets);
    });
  });
}
