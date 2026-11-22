import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/services/fake_data.dart';

/// #34: your order includes an equal part of the dishes others shared.
void main() {
  final outing = FakeData.fridayDinner; // Sara shares a 240 EGP Mezze, 4 going

  test('shared dishes the others added count for you too', () {
    expect(outing.sharedTotalExcept('youssef'), Money.egp(240));
    // Sara added it herself, so it isn't "the others'" for her.
    expect(outing.sharedTotalExcept('sara'), Money.zero);
  });

  test('your order part is your dishes plus an equal part of shared ones', () {
    for (final id in ['youssef', 'sara', 'omar', 'ali']) {
      expect(
        outing.orderPartOf(id),
        outing.ownOrderTotal(id) + Money.egp(60),
        reason: id,
      );
    }
  });
}
