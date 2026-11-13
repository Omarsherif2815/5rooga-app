import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/router.dart';

import '../fixtures/outings.dart';
import '../helpers.dart';
import '../providers/outings_live_test.dart'
    show pendingJson, phone, seeded, settle, venuePhone;

/// The test lunch with its bill closed: Youssef paid online, Sara and Omar
/// are paying cash.
Outing closedLunch() => lunchRequest(status: OutingStatus.billClosed).copyWith(
  paymentStatuses: const {
    'youssef': PaymentStatus.paidOnline,
    'sara': PaymentStatus.cashPending,
    'omar': PaymentStatus.cashPending,
  },
);

void main() {
  test('demo: confirming the last cash payment settles the outing', () async {
    final outings = OutingsProvider(demoOutingsWith(closedLunch()));

    await outings.confirmCash(lunchId, 'sara');
    expect(outings.byId(lunchId).status, OutingStatus.billClosed);

    await outings.confirmCash(lunchId, 'omar');
    expect(outings.byId(lunchId).statusOf('omar'), PaymentStatus.paidCash);
    expect(outings.byId(lunchId).status, OutingStatus.settled);
  });

  test('live: cash is saved, and the last confirmation settles', () async {
    final db = seeded('-N4', {...pendingJson(), 'status': 'confirmed'})
      ..managers.add('cafe-nile');
    final youssef = await phone(db, 'youssef');
    await youssef.closeBill('-N4');
    final sara = await phone(db, 'sara');
    final venue = await venuePhone(db);

    // Each member saves their own "Cash pending".
    youssef.setMyPayment('-N4', PaymentStatus.cashPending);
    sara.setMyPayment('-N4', PaymentStatus.cashPending);
    await youssef.pendingWrites;
    await sara.pendingWrites;
    await settle();
    expect(db.at('outings/-N4/paymentStatuses'), {
      'youssef': 'cashPending',
      'sara': 'cashPending',
    });

    // The venue confirms; only the last one settles the outing.
    await venue.confirmCash('-N4', 'youssef');
    expect(db.at('outings/-N4/status'), 'billClosed');
    await venue.confirmCash('-N4', 'sara');
    expect(db.at('outings/-N4/paymentStatuses/sara'), 'paidCash');
    expect(db.at('outings/-N4/status'), 'settled');
    expect(db.at('outings/-N4/isLive'), false);
    expect(venue.byId('-N4').status, OutingStatus.settled);
    await settle();
    expect(youssef.byId('-N4').status, OutingStatus.settled);
  });

  testWidgets('the venue confirms the last cash and sees "Settled"', (
    tester,
  ) async {
    final outings = OutingsProvider(demoOutingsWith(closedLunch()))
      ..confirmCash(lunchId, 'sara');
    await pumpRoute(
      tester,
      Routes.manageBooking,
      arguments: lunchId,
      outings: outings,
    );

    final confirm = find.bySemanticsLabel('Confirm cash from Omar');
    await tester.scrollUntilVisible(confirm, 200);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes, received'));
    await tester.pumpAndSettle();

    expect(
      find.text('Omar\'s cash is confirmed. Everyone has paid.'),
      findsOneWidget,
    );
    expect(find.text('Everyone has paid. Settled.'), findsOneWidget);
    expect(find.text('Mark as settled'), findsNothing);
  });
}
