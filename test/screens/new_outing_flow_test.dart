import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/router.dart';

import '../helpers.dart';

/// The whole flow: create → vote → order → deposit → book → bill.
void main() {
  Future<void> tapText(WidgetTester tester, String text) async {
    // The places list sits below the squad, so it may need a scroll first.
    if (find.text(text).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.text(text),
        200,
        scrollable: find.byType(Scrollable).first,
      );
    }
    // Centred, so nothing (like the app bar) covers it.
    await Scrollable.ensureVisible(
      tester.element(find.text(text).first),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).first);
    await tester.pumpAndSettle();
  }

  testWidgets('the Create button says what is missing', (tester) async {
    await pumpRoute(tester, Routes.newOuting);

    FilledButton create() => tester.widget<FilledButton>(
      find.ancestor(
        of: find.textContaining(RegExp('Give|Pick|Invite|Create')),
        matching: find.byType(FilledButton),
      ),
    );

    expect(find.text('Give the outing a name'), findsOneWidget);
    expect(create().onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'Thursday hangout');
    await tester.pumpAndSettle();
    expect(find.text('Pick at least one place'), findsOneWidget);

    await tapText(tester, 'Café Nile');
    expect(find.text('Invite at least one friend'), findsOneWidget);

    await tapText(tester, 'Sara');
    expect(find.text('Create and invite 1'), findsOneWidget);
    expect(create().onPressed, isNotNull);
  });

  testWidgets('create with two places, vote, order, pay and book', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.home);

    // Create: two places to vote on, two friends.
    await tapText(tester, 'NEW OUTING');
    await tester.enterText(find.byType(TextField), 'Thursday hangout');
    await tester.pumpAndSettle();
    await tapText(tester, 'Café Nile');
    await tapText(tester, 'Sakia Rooftop');
    await tester.scrollUntilVisible(
      find.text('2 places picked · your friends will vote'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('2 places picked · your friends will vote'),
      findsOneWidget,
    );
    // The squad (friends) is above the places.
    await tester.scrollUntilVisible(
      find.text('Sara'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tapText(tester, 'Sara');
    await tapText(tester, 'Omar');
    await tapText(tester, 'Create and invite 2');

    // Vote: Sara picked Café Nile, Omar Sakia Rooftop (fake replies).
    expect(find.text('THURSDAY HANGOUT'), findsOneWidget);
    expect(find.textContaining('VOTING BETWEEN 2 PLACES'), findsOneWidget);
    expect(find.text('2 OF 3 VOTED'), findsOneWidget);
    await tapText(tester, 'CAFÉ NILE');
    expect(find.text('3 OF 3 VOTED'), findsOneWidget);

    await tapText(tester, 'Go with Café Nile');
    expect(find.text('This closes the vote for everyone.'), findsOneWidget);
    await tapText(tester, 'Close vote');

    // Order: Café Nile needs it. Friends have already ordered.
    expect(find.textContaining('CAFÉ NILE · '), findsOneWidget);
    expect(find.text('2 OF 3 ORDERED'), findsOneWidget);
    await tapText(tester, 'Order from the menu');

    // The photo menu: friends' picks first, then sections.
    expect(find.text('Thursday hangout · order ahead'), findsOneWidget);
    expect(find.text('Popular at your table'), findsOneWidget);
    expect(find.text('Tap a dish to add it to your order.'), findsOneWidget);

    // Tap a dish, then choose who it's for.
    await tapText(tester, 'MIXED GRILL');
    await tapText(tester, 'Add for me');
    expect(find.text('Mixed grill added for you.'), findsOneWidget);
    await tapText(tester, 'MEZZE PLATTER');
    await tapText(tester, 'Share with table');
    await tapText(tester, 'Add to the table');
    expect(find.bySemanticsLabel('2 items · 365 EGP'), findsOneWidget);

    // Review: 285 + 240 ÷ 3 = 365, about 466 with service and VAT.
    await tapText(tester, 'Review');
    expect(find.text('≈ 466 EGP'), findsOneWidget);
    await tapText(tester, 'Confirm my order');

    // Everyone ordered, so the booking request goes to Café Nile. In the
    // demo the venue accepts at once, and only then are the deposits open
    // (friends already paid).
    expect(find.text('Your order is saved.'), findsOneWidget);
    expect(find.bySemanticsLabel('Step 4 of 6: Deposits'), findsOneWidget);
    await tapText(tester, 'Pay my deposit');
    await tapText(tester, 'Card');
    await tapText(tester, 'Pay 200 EGP');

    // I'm the organizer and everyone has paid: confirm the booking.
    await tapText(tester, 'Confirm booking');
    expect(find.text('You are booked at Café Nile'), findsOneWidget);
    expect(find.text('5ROOGA · BOOKED'), findsOneWidget);

    // The bill can be opened (and paid ahead).
    await tapText(tester, 'View bill');
    expect(find.text('THE BILL'), findsOneWidget);
    expect(find.text('Thursday hangout · Café Nile'), findsOneWidget);
  });

  testWidgets('one place skips the vote', (tester) async {
    await pumpRoute(tester, Routes.newOuting);

    await tester.enterText(find.byType(TextField), 'Bowling again');
    await tester.pumpAndSettle();
    await tapText(tester, 'Strike Alley Maadi');
    await tapText(tester, 'Ali');
    await tapText(tester, 'Create and invite 1');

    expect(find.text('WHERE TO?'), findsNothing);
    expect(find.textContaining('STRIKE ALLEY MAADI · '), findsOneWidget);
    // Bowling needs a deposit but no ordering: Request → Deposits →
    // Booked → Bill. The demo venue accepts the request at once.
    expect(find.bySemanticsLabel('Step 2 of 4: Deposits'), findsOneWidget);
    expect(find.text('Pay my deposit'), findsOneWidget);
  });
}
