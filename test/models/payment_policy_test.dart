import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/logic/split.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/outing_writes.dart';

/// Change #28: the venue's payment policy (none | deposit | full).
///
/// Lunch at Sakia Rooftop (full payment): Youssef sweet feteer 150, Sara
/// sahlab 70, Omar mint tea 45. Subtotal 265, service 32, VAT 42 = 339 EGP,
/// split You 192, Sara 89, Omar 58.
Outing rooftopLunch({
  OutingStatus status = OutingStatus.pendingVenue,
  Map<String, Money> prepay = const {},
  Set<String> depositsPaid = const {},
  Map<String, Map<String, int>>? orders,
}) => Outing(
  id: 'rooftop',
  name: 'Rooftop lunch',
  date: DateTime(2026, 11, 20, 13),
  organizerId: 'youssef',
  status: status,
  members: const [FakeData.youssef, FakeData.sara, FakeData.omar],
  currentUserId: 'youssef',
  candidates: const [FakeData.sakiaRooftop],
  venue: FakeData.sakiaRooftop,
  orders:
      orders ??
      const {
        'youssef': {'feteer': 1},
        'sara': {'sahlab': 1},
        'omar': {'tea': 1},
      },
  ordersConfirmed: const {'youssef', 'sara', 'omar'},
  prepay: prepay,
  depositsPaid: depositsPaid,
);

const frozen = {
  'youssef': Money.egp(192),
  'sara': Money.egp(89),
  'omar': Money.egp(58),
};

void main() {
  group('Venue.paymentPolicy', () {
    test('venues saved before #28 read their deposit as the policy', () {
      final withDeposit = Venue.fromJson('v', {
        'name': 'A',
        'area': 'B',
        'kind': 'padel',
        'deposit': 10000,
      });
      expect(withDeposit.paymentPolicy, PaymentPolicy.deposit);
      expect(withDeposit.policyLabel, '100 EGP deposit');
      final without = Venue.fromJson('v', {
        'name': 'A',
        'area': 'B',
        'kind': 'cafe',
      });
      expect(without.paymentPolicy, PaymentPolicy.none);
      expect(without.policyLabel, 'Pay at the venue');
    });

    test('the stored policy wins and round-trips through JSON', () {
      final venue = FakeData.cafeNile.copyWith(
        paymentPolicy: PaymentPolicy.none,
      );
      expect(venue.needsDeposit, isFalse);
      expect(venue.paysBefore, isFalse);
      final json = venue.toJson();
      expect(json['paymentPolicy'], 'none');
      expect(json['deposit'], 20000); // kept for switching back
      expect(
        Venue.fromJson('cafe-nile', json).paymentPolicy,
        PaymentPolicy.none,
      );
    });

    test('full payment needs a pre-order', () {
      expect(FakeData.sakiaRooftop.paysInFull, isTrue);
      expect(FakeData.sakiaRooftop.policyLabel, 'Pay in full before');
      final noPreorder = FakeData.sakiaRooftop.copyWith(needsPreorder: false);
      expect(noPreorder.paysInFull, isFalse);
      expect(noPreorder.policyLabel, 'Pay at the venue');
    });
  });

  group('full payment', () {
    test('everyone pays their whole pre-order share; it adds up', () {
      final o = rooftopLunch();
      expect(o.stages, contains(OutingStage.deposits));
      expect(o.fullPrepayments, frozen);
      expect(Money.sum(o.fullPrepayments.values), splitBill(o.bill).total);
    });

    test('the venue accepting freezes the shares (demo)', () async {
      final outings = OutingsProvider([...FakeData.outings, rooftopLunch()]);
      expect(await outings.acceptBooking('rooftop'), isTrue);
      final o = outings.byId('rooftop');
      expect(o.status, OutingStatus.deposits);
      expect(o.prepay, frozen);
      expect(o.prepaymentOf('youssef'), const Money.egp(192));

      outings.payMyDeposit('rooftop');
      expect(outings.byId('rooftop').hasPaidDeposit('youssef'), isTrue);
      expect(outings.byId('rooftop').depositsCollected, const Money.egp(192));
    });

    test('the pre-order is locked once the shares are frozen', () {
      final outings = OutingsProvider([
        ...FakeData.outings,
        rooftopLunch(status: OutingStatus.deposits, prepay: frozen),
      ]);
      outings.confirmMyOrder(
        'rooftop',
        own: const {'coffee': 3},
        shared: const {},
      );
      expect(outings.byId('rooftop').orders['youssef'], {'feteer': 1});
    });

    test('someone with nothing to pay before counts as paid', () {
      final o = rooftopLunch(
        status: OutingStatus.deposits,
        prepay: const {
          'youssef': Money.egp(281),
          'sara': Money.egp(58),
          'omar': Money.zero,
        },
      );
      expect(o.hasPaidDeposit('omar'), isTrue);
      expect(o.hasPaidDeposit('sara'), isFalse);
    });

    test('at the end only extras ordered at the table are left', () {
      // Booked and prepaid; Youssef adds a Turkish coffee (55) at the table.
      final o = rooftopLunch(
        status: OutingStatus.confirmed,
        prepay: frozen,
        depositsPaid: const {'youssef', 'sara', 'omar'},
        orders: const {
          'youssef': {'feteer': 1, 'coffee': 1},
          'sara': {'sahlab': 1},
          'omar': {'tea': 1},
        },
      );
      final split = splitBill(o.bill);
      // 320 + service 38 + VAT 50 = 408 EGP, 339 of it paid before.
      expect(split.total, const Money.egp(408));
      expect(split.leftToPay, const Money.egp(69));
      expect(split.shareOf('sara').toPay, Money.zero);
      expect(Money.sum(split.shares.map((s) => s.toPay)), split.leftToPay);
    });
  });

  group('OutingWrites.accept', () {
    test('saves the frozen shares at a venue that takes full payment', () {
      expect(
        OutingWrites.accept('-N1', FakeData.sakiaRooftop, prepay: frozen),
        {
          'outings/-N1/status': 'deposits',
          'outings/-N1/prepay': {'youssef': 19200, 'sara': 8900, 'omar': 5800},
        },
      );
    });

    test('nothing to pay before: booked at once', () {
      expect(
        OutingWrites.accept(
          '-N1',
          FakeData.sakiaRooftop,
          prepay: const {'youssef': Money.zero},
        ),
        {
          'outings/-N1/status': 'confirmed',
          'outings/-N1/prepay': {'youssef': 0},
        },
      );
      final atVenue = FakeData.cafeNile.copyWith(
        paymentPolicy: PaymentPolicy.none,
      );
      expect(OutingWrites.accept('-N1', atVenue), {
        'outings/-N1/status': 'confirmed',
      });
    });
  });

  group('InstaPay deposits (#29)', () {
    test('pending until the venue confirms; the last one books', () {
      // Friday dinner: Sara and Ali have paid, You and Omar haven't.
      final outings = OutingsProvider([
        FakeData.fridayDinner.copyWith(depositsPending: const {}),
      ]);
      outings.sendDepositByInstapay('friday-dinner');
      var o = outings.byId('friday-dinner');
      expect(o.hasPendingDeposit('youssef'), isTrue);
      expect(o.hasPaidDeposit('youssef'), isFalse);

      // Only a pending deposit can be confirmed.
      outings.confirmDeposit('friday-dinner', 'omar');
      expect(outings.byId('friday-dinner').hasPaidDeposit('omar'), isFalse);

      outings.confirmDeposit('friday-dinner', 'youssef');
      o = outings.byId('friday-dinner');
      expect(o.hasPaidDeposit('youssef'), isTrue);
      expect(o.hasPendingDeposit('youssef'), isFalse);
      expect(o.status, OutingStatus.deposits, reason: 'Omar still owes');
    });

    test('the venue confirming the last deposit books the outing', () {
      final outings = OutingsProvider([
        FakeData.fridayDinner.copyWith(
          depositsPaid: const {'sara', 'ali', 'omar'},
          depositsPending: const {'youssef'},
        ),
      ]);
      outings.confirmDeposit('friday-dinner', 'youssef');
      expect(outings.byId('friday-dinner').status, OutingStatus.confirmed);
    });

    test('pending deposits round-trip through JSON and the writes', () {
      final o = FakeData.fridayDinner.copyWith(depositsPending: const {'omar'});
      final back = Outing.fromJson(o.id, o.toJson(), currentUserId: 'youssef');
      expect(back.depositsPending, {'omar'});
      expect(OutingWrites.depositByInstapay('o1', 'omar'), {
        'outings/o1/depositsPending/omar': true,
      });
      expect(OutingWrites.confirmDeposit('o1', 'omar'), {
        'outings/o1/depositsPaid/omar': true,
        'outings/o1/depositsPending/omar': null,
      });
    });
  });
}
