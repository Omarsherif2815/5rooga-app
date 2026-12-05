import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/bill_split.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/services/fake_data.dart';

import '../helpers.dart';

/// #39: after the bill is closed, someone whose deposit is bigger than their
/// share is told the venue gives money back, and their seat shows done.
void main() {
  PersonShare share(String id, int before) => PersonShare(
    personId: id,
    isException: false,
    beforeDeposit: Money.egp(before),
    deposit: Money.egp(200),
  );

  Outing closedWith(List<PersonShare> shares) {
    final friday = FakeData.outings.firstWhere((o) => o.id == 'friday-dinner');
    return friday.copyWith(
      status: OutingStatus.billClosed,
      closedBill: ClosedBill(
        closedAt: DateTime.utc(2026, 12, 5),
        subtotal: Money.egp(300),
        service: Money.egp(36),
        vat: Money.egp(47),
        depositsPaid: Money.egp(800),
        leftToPay: Money.egp(-417),
        shares: {for (final s in shares) s.personId: s},
      ),
    );
  }

  testWidgets('the venue gives you money back; your seat is done', (
    tester,
  ) async {
    final outing = closedWith([
      share('youssef', 40),
      share('sara', 141),
      share('omar', 100),
      share('ali', 102),
    ]);
    await pumpRoute(
      tester,
      Routes.outing,
      arguments: outing.id,
      outings: OutingsProvider([outing]),
    );

    expect(find.text('−160 EGP'), findsOneWidget);
    expect(find.text('Café Nile gives you 160 EGP back.'), findsOneWidget);
    expect(find.textContaining('You pay once'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('You, done')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a deposit that covers the share exactly: nothing to pay', (
    tester,
  ) async {
    final outing = closedWith([share('youssef', 200), share('sara', 383)]);
    await pumpRoute(
      tester,
      Routes.outing,
      arguments: outing.id,
      outings: OutingsProvider([outing]),
    );

    expect(
      find.text('Your deposit covers it. Nothing to pay.'),
      findsOneWidget,
    );
  });
}
