import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/services/fake_data.dart';

/// #34: your order includes an equal part of the dishes others shared.
void main() {
  final outing = FakeData.fridayDinner; // Sara shares a 240 EGP Mezze, 4 going

  test('shared dishes the others added count for you too', () {
    expect(outing.sharedPartFromOthers('youssef'), Money.egp(60));
    // Sara added it herself, so it isn't "the others'" for her.
    expect(outing.sharedPartFromOthers('sara'), Money.zero);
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

  test('a dish Sara shares with Ali only counts for the two of them', () {
    final picked = outing.copyWith(
      sharedWith: {
        'sara': {
          'mezze': {'ali'},
        },
      },
    );
    expect(picked.sharedPartFromOthers('youssef'), Money.zero);
    expect(picked.sharedPartFromOthers('ali'), Money.egp(120));
    expect(
      picked.orderPartOf('sara'),
      picked.ownOrderTotal('sara') + Money.egp(120),
    );
    expect(picked.sharedLabel('sara', 'mezze'), 'Shared with Sara, Ali');
    // It survives a trip through the database JSON.
    final again = Outing.fromJson(
      picked.id,
      picked.toJson(),
      currentUserId: picked.currentUserId,
    );
    expect(again.sharedWith, picked.sharedWith);
    expect(again.items.first.sharedWith, {'sara', 'ali'});
  });
}
