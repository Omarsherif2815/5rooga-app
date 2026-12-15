import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/services/fake_data.dart';

/// #34: your order includes an equal part of the dishes others shared.
/// [o] as database JSON, with everyone marked as joined (the demo outing
/// counts everyone as going without a `joined` list).
Map<String, dynamic> everyoneJoined(Outing o) => {
  ...o.toJson(),
  'joined': {for (final m in o.members) m.id: true},
};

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
      everyoneJoined(picked),
      currentUserId: picked.currentUserId,
    );
    expect(again.sharedWith, picked.sharedWith);
    expect(again.items.first.sharedWith, {'sara', 'ali'});
  });

  group('people pay part of a shared dish only after accepting it', () {
    final asked = outing.copyWith(
      sharedWith: {
        'sara': {
          'mezze': {'ali', 'omar'},
        },
      },
      shareReplies: const {},
    );

    test('nobody accepted yet: Sara pays the whole dish', () {
      expect(asked.acceptedSharers('sara', 'mezze'), {'sara'});
      expect(asked.sharedPartFromOthers('ali'), Money.zero);
      expect(asked.items.first.sharedWith, {'sara'});
      expect(
        asked.sharedLabel('sara', 'mezze'),
        'To share with Omar, Ali · waiting for them to accept',
      );
    });

    test('Ali accepts, Omar declines: split between Sara and Ali', () {
      final answered = asked.copyWith(
        shareReplies: {
          'ali': {'sara~mezze': true},
          'omar': {'sara~mezze': false},
        },
      );
      expect(answered.sharedPartFromOthers('ali'), Money.egp(120));
      expect(answered.sharedPartFromOthers('omar'), Money.zero);
      expect(answered.sharedLabel('sara', 'mezze'), 'Shared with Sara, Ali');
      expect(answered.waitingToShare('sara', 'mezze'), isEmpty);
    });

    test('the people asked see a request until they answer', () {
      final forAli = Outing.fromJson(
        asked.id,
        everyoneJoined(asked),
        currentUserId: 'ali',
      );
      expect(forAli.shareRequests.single.adder, 'sara');
      expect(forAli.shareRequests.single.dishId, 'mezze');
      // Youssef wasn't asked.
      expect(asked.shareRequests, isEmpty);
      final answeredAli = forAli.copyWith(
        shareReplies: {
          'ali': {'sara~mezze': false},
        },
      );
      expect(answeredAli.shareRequests, isEmpty);
    });

    test('the menu estimate assumes everyone asked accepts', () {
      expect(asked.sharersOf('sara', 'mezze', null, true), [
        'sara',
        'omar',
        'ali',
      ]);
    });
  });
}
