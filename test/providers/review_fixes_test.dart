import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/router.dart';

import '../helpers.dart';
import 'outings_live_test.dart'
    show FakeOutingsApi, pendingJson, phone, seeded, session, settle;

/// Live fixes from the phase 4 review: no backend yet (deposits), the
/// organizer acting as the venue, and the closed bill being final.
void main() {
  test('no backend: the organizer books without deposits', () async {
    // Nobody could pay a deposit (no online payments yet).
    final db = seeded('-N5', {
      ...pendingJson(),
      'status': 'deposits',
      'depositsPaid': null,
    });
    final youssef = await phone(db, 'youssef');

    youssef.confirmBooking('-N5');
    await youssef.pendingWrites;
    expect(db.writes, isEmpty, reason: 'deposits are still missing');

    youssef.confirmBooking('-N5', withoutDeposits: true);
    await youssef.pendingWrites;
    expect(db.writes.single, {'outings/-N5/status': 'confirmed'});
    expect(youssef.byId('-N5').status, OutingStatus.confirmed);
  });

  test('who pays 0 is locked once the bill is closed', () async {
    final db = seeded('-N4', {...pendingJson(), 'status': 'confirmed'});
    final youssef = await phone(db, 'youssef');
    await youssef.closeBill('-N4');
    await settle();
    final writes = db.writes.length;

    final changed = youssef.setExceptions('-N4', {'sara': 'Birthday'});
    await youssef.pendingWrites;
    expect(changed, isFalse);
    expect(db.writes, hasLength(writes), reason: 'nothing is sent');
    expect(youssef.byId('-N4').exceptionReasons, isEmpty);
    expect(youssef.byId('-N4').canEditExceptions, isFalse);
  });

  test('a venue without a manager: the organizer confirms cash and '
      'settles', () async {
    final db = seeded('-N4', {...pendingJson(), 'status': 'confirmed'});
    final youssef = await phone(db, 'youssef');
    expect(await youssef.venueHasManager('-N4'), isFalse);
    await youssef.closeBill('-N4');
    final sara = await phone(db, 'sara');
    youssef.setMyPayment('-N4', PaymentStatus.cashPending);
    sara.setMyPayment('-N4', PaymentStatus.cashPending);
    await youssef.pendingWrites;
    await sara.pendingWrites;
    await settle();

    await youssef.confirmCash('-N4', 'youssef');
    await youssef.confirmCash('-N4', 'sara');
    expect(db.at('outings/-N4/paymentStatuses/sara'), 'paidCash');
    expect(db.at('outings/-N4/status'), 'settled');
  });

  testWidgets('the bill screen shows the closed bill and, without a '
      'manager, lets the organizer confirm cash', (tester) async {
    final db = seeded('-N4', {...pendingJson(), 'status': 'confirmed'});
    // Not phone(): the app's providers dispose it at the end.
    final youssef = (await tester.runAsync(() async {
      final outings = OutingsProvider(null, FakeOutingsApi(db))
        ..useSession(session('youssef'));
      await settle();
      await outings.closeBill('-N4');
      final sara = await phone(db, 'sara');
      sara.setMyPayment('-N4', PaymentStatus.cashPending);
      await sara.pendingWrites;
      await settle();
      return outings;
    }))!;
    final closed = youssef.byId('-N4').closedBill!;

    // Mariam joins after the bill is closed: the screen keeps the snapshot.
    await tester.runAsync(() async {
      db.apply({
        'outings/-N4/members/mariam': {'name': 'Mariam', 'colorIndex': 3},
        'outings/-N4/joined/mariam': true,
      });
      await settle();
    });

    expect(
      youssef.byId('-N4').goingIds.length,
      greaterThan(closed.shares.length),
      reason: 'Mariam is going now',
    );

    await pumpRoute(tester, Routes.bill, arguments: '-N4', outings: youssef);
    await tester.runAsync(settle);
    await tester.pumpAndSettle();

    expect(find.text('${closed.shares.length} people'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Cash received'), 200);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Confirm cash from Sara'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
