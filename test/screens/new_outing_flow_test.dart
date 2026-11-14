import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/router.dart';

import '../helpers.dart';

/// The whole flow: create → vote → order → deposit → book → bill.
void main() {
  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).first);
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
    expect(find.text('Create outing'), findsOneWidget);
    expect(create().onPressed, isNotNull);
  });

  testWidgets('create with two places, vote, order, pay and book', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.home);

    // Create: two places to vote on, two friends.
    await tapText(tester, 'New outing');
    await tester.enterText(find.byType(TextField), 'Thursday hangout');
    await tester.pumpAndSettle();
    await tapText(tester, 'Café Nile');
    await tapText(tester, 'Sakia Rooftop');
    expect(
      find.text('2 places picked · your friends will vote'),
      findsOneWidget,
    );
    await tapText(tester, 'Sara');
    await tapText(tester, 'Omar');
    await tapText(tester, 'Create outing');

    // Vote: Sara picked Café Nile, Omar Sakia Rooftop (fake replies).
    expect(find.text('Outing'), findsOneWidget);
    expect(find.text('Voting between 2 places'), findsOneWidget);
    expect(find.text('2 of 3 voted'), findsOneWidget);
    await tapText(tester, 'Café Nile');
    expect(find.text('3 of 3 voted'), findsOneWidget);

    await tapText(tester, 'Go with Café Nile');
    expect(find.text('This closes the vote for everyone.'), findsOneWidget);
    await tapText(tester, 'Close vote');

    // Order: Café Nile needs it. Friends have already ordered.
    expect(find.text('Café Nile · Zamalek'), findsOneWidget);
    expect(find.text('2 of 3 ordered'), findsOneWidget);
    await tapText(tester, 'Order from the menu');

    // The photo menu: friends' picks first, then sections.
    expect(find.text('Thursday hangout · order ahead'), findsOneWidget);
    expect(find.text('Popular at your table'), findsOneWidget);
    expect(find.text('Tap a dish to add it to your order.'), findsOneWidget);

    // Tap a dish, then choose who it's for.
    await tapText(tester, 'Mixed grill');
    await tapText(tester, 'Add for me');
    expect(find.text('Mixed grill added for you.'), findsOneWidget);
    await tapText(tester, 'Mezze platter');
    await tapText(tester, 'Share with the table');
    expect(find.text('2 items · 365 EGP'), findsOneWidget);

    // Review: 285 + 240 ÷ 3 = 365, about 466 with service and VAT.
    await tapText(tester, 'Review order');
    expect(find.text('≈ 466 EGP'), findsOneWidget);
    await tapText(tester, 'Confirm my order');

    // Everyone ordered, so the booking request goes to Café Nile. In the
    // demo the venue accepts at once, and only then are the deposits open
    // (friends already paid).
    expect(find.text('Your order is saved.'), findsOneWidget);
    expect(find.bySemanticsLabel('Step 3 of 6, Request, done'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Step 4 of 6, Deposits, current step'),
      findsOneWidget,
    );
    await tapText(tester, 'Pay my deposit');
    await tapText(tester, 'Card');
    await tapText(tester, 'Pay 200 EGP');

    // I'm the organizer and everyone has paid: confirm the booking.
    await tapText(tester, 'Confirm booking');
    expect(find.text('You are booked at Café Nile'), findsOneWidget);

    // The bill can be opened (and paid ahead).
    await tapText(tester, 'View bill');
    expect(find.text('The bill'), findsOneWidget);
    expect(find.text('Thursday hangout · Café Nile'), findsOneWidget);
  });

  testWidgets('one place skips the vote', (tester) async {
    await pumpRoute(tester, Routes.newOuting);

    await tester.enterText(find.byType(TextField), 'Bowling again');
    await tester.pumpAndSettle();
    await tapText(tester, 'Strike Alley Maadi');
    await tapText(tester, 'Ali');
    await tapText(tester, 'Create outing');

    expect(find.text('Where should we go?'), findsNothing);
    expect(find.text('Strike Alley Maadi · Maadi'), findsOneWidget);
    // Bowling needs a deposit but no ordering: Request → Deposits →
    // Booked → Bill. The demo venue accepts the request at once.
    expect(
      find.bySemanticsLabel('Step 2 of 4, Deposits, current step'),
      findsOneWidget,
    );
    expect(find.text('Pay my deposit'), findsOneWidget);
  });
}
