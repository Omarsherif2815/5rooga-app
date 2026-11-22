import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/router.dart';

import '../helpers.dart';

void main() {
  // Opens the Friday dinner outing.
  Future<void> openFriday(WidgetTester tester) =>
      pumpRoute(tester, Routes.outing, arguments: 'friday-dinner');

  testWidgets('shows the Friday dinner outing', (tester) async {
    await openFriday(tester);

    expect(find.text('FRIDAY DINNER'), findsOneWidget);
    expect(
      find.text('CAFÉ NILE · THU 12 NOV · KICK-OFF 8:00 PM'),
      findsOneWidget,
    );
    expect(find.text('Organised by Sara · 4 going'), findsOneWidget);
    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('DEPOSITS'), findsWidgets);
    // The line-up drawn as Café Nile, with who paid their deposit.
    expect(
      find.bySemanticsLabel(
        RegExp(
          '^Restaurant · table 7. You, waiting; Sara, done; '
          'Omar, head of the table, birthday; Ali, done',
        ),
      ),
      findsOneWidget,
    );
    // Your share so far, with a way into the bill.
    expect(find.text('YOUR SHARE'), findsOneWidget);
    expect(find.text('780 EGP'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('2 OF 4 PAID'), 100);
    expect(
      find.text('400 / 800 EGP collected · 200 EGP each', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('View bill'), findsOneWidget);
    expect(find.text('Pay my deposit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only the steps that apply are shown, with their state', (
    tester,
  ) async {
    await openFriday(tester);

    // One place, so no vote. Café Nile needs ordering and a deposit; the
    // booking request comes before the deposits (#20).
    expect(find.bySemanticsLabel('Step 3 of 5: Deposits'), findsOneWidget);
    for (final step in ['ORDER', 'REQUEST', 'BOOKED', 'BILL']) {
      expect(find.text(step), findsOneWidget);
    }
    expect(find.text('VOTE'), findsNothing);
  });

  testWidgets('paying my deposit asks first, then updates outing and bill', (
    tester,
  ) async {
    await openFriday(tester);

    await tester.tap(find.text('Pay my deposit'));
    await tester.pumpAndSettle();
    // #29: Card or InstaPay first (no cash before the booking).
    expect(find.text('How do you want to pay your deposit?'), findsOneWidget);
    expect(find.text('Cash at the venue'), findsNothing);
    await tester.tap(find.text('Card'));
    await tester.pumpAndSettle();
    expect(find.text('Pay your deposit?'), findsOneWidget);
    await tester.tap(find.text('Pay 200 EGP'));
    await tester.pumpAndSettle();

    expect(find.text('Deposit paid: 200 EGP.'), findsOneWidget);
    expect(
      find.text('Your deposit is paid. Waiting for 1 more person.'),
      findsOneWidget,
    );
    // My share drops by my deposit.
    expect(find.text('580 EGP'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('3 OF 4 PAID'), 100);

    await tester.tap(find.text('View bill'));
    await tester.pumpAndSettle();
    expect(find.text('THE BILL'), findsOneWidget);
    expect(find.text('−600 EGP'), findsOneWidget);
    expect(find.bySemanticsLabel('Left to pay 2,133 EGP'), findsOneWidget);
  });

  testWidgets('a deposit sent by InstaPay waits for the venue', (tester) async {
    await openFriday(tester);

    await tester.tap(find.text('Pay my deposit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('InstaPay'));
    await tester.pumpAndSettle();
    expect(find.text('Pay your deposit by InstaPay'), findsOneWidget);
    expect(find.textContaining('Send 200 EGP'), findsOneWidget);
    await tester.tap(find.text('Yes, I sent it'));
    await tester.pumpAndSettle();

    expect(
      find.text('You sent it by InstaPay. Waiting for Café Nile to confirm.'),
      findsOneWidget,
    );
    expect(find.text('Pay my deposit'), findsNothing);
    // Omar's (demo) InstaPay deposit is pending too.
    await tester.scrollUntilVisible(find.text('INSTAPAY PENDING').first, 100);
    expect(find.text('2 OF 4 PAID'), findsOneWidget);
  });

  testWidgets('the Bill step opens the bill', (tester) async {
    await openFriday(tester);
    await tester.tap(find.text('BILL'));
    await tester.pumpAndSettle();
    expect(find.text('THE BILL'), findsOneWidget);
  });

  testWidgets('voting on someone else\'s outing', (tester) async {
    await pumpRoute(tester, Routes.outing, arguments: 'escape-room');

    expect(
      find.text('VOTING BETWEEN 2 PLACES · DATE TO BE DECIDED'),
      findsOneWidget,
    );
    expect(find.text('Organised by Ali · 4 going'), findsOneWidget);
    expect(find.text('WHERE TO?'), findsOneWidget);
    expect(find.text('3 OF 4 VOTED'), findsOneWidget);
    expect(find.text('Tap a place above to vote.'), findsOneWidget);

    await tester.tap(find.text('PUZZLE BOX'));
    await tester.pumpAndSettle();

    expect(find.text('4 OF 4 VOTED'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(', 2 votes')), findsNWidgets(2));
    expect(
      find.text('Thanks for voting! Ali will pick the place.'),
      findsOneWidget,
    );
    // Only the organizer can close the vote.
    expect(find.textContaining('Go with'), findsNothing);
  });

  testWidgets('bottom buttons fit on one line', (tester) async {
    await openFriday(tester);
    final lineHeight = tester.getSize(find.text('Pay my deposit')).height;
    expect(tester.getSize(find.text('View bill')).height, lineHeight);
  });

  testWidgets('touch targets are at least 48 dp', (tester) async {
    await openFriday(tester);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });
}
