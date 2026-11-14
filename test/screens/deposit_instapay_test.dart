import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/providers/todos.dart';
import 'package:rooga/router.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/outing_writes.dart';

import '../helpers.dart';

/// Change #29: a deposit sent by InstaPay is confirmed by the venue.
void main() {
  testWidgets('the venue confirms an InstaPay deposit', (tester) async {
    // Bowling night (demo): Sara sent her deposit by InstaPay.
    final outings = OutingsProvider();
    await pumpRoute(
      tester,
      Routes.manageBooking,
      arguments: 'bowling-night',
      outings: outings,
    );

    final confirm = find.bySemanticsLabel(
      'Confirm the InstaPay deposit from Sara',
    );
    await tester.scrollUntilVisible(confirm, 200);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.text('InstaPay from Sara received?'), findsOneWidget);
    await tester.tap(find.text('Yes, received'));
    await tester.pumpAndSettle();

    expect(find.text("Sara's InstaPay is confirmed."), findsOneWidget);
    final o = outings.byId('bowling-night');
    expect(o.hasPaidDeposit('sara'), isTrue);
    expect(o.depositsPending, isEmpty);
  });

  testWidgets('the venue says an InstaPay deposit never arrived', (
    tester,
  ) async {
    // Friday dinner at Café Nile (the demo manager's venue): Omar sent his
    // deposit by InstaPay.
    final outings = OutingsProvider();
    await pumpRoute(
      tester,
      Routes.manageBooking,
      arguments: 'friday-dinner',
      outings: outings,
    );

    final confirm = find.bySemanticsLabel(
      'Confirm the InstaPay deposit from Omar',
    );
    await tester.scrollUntilVisible(confirm, 200);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not received'));
    await tester.pumpAndSettle();

    expect(
      find.text('Omar is asked to pay the deposit again.'),
      findsOneWidget,
    );
    final o = outings.byId('friday-dinner');
    expect(o.hasPendingDeposit('omar'), isFalse);
    expect(o.hasPaidDeposit('omar'), isFalse);
    expect(OutingWrites.rejectDeposit('o1', 'omar'), {
      'outings/o1/depositsPending/omar': null,
    });
  });

  test('a pending InstaPay deposit is not a to-do on Home', () {
    final o = FakeData.fridayDinner.copyWith(depositsPending: {'youssef'});
    final todos = todosFor([o]);
    expect(todos.where((t) => t.kind == TodoKind.deposit), isEmpty);
  });
}
