import 'money.dart';
import 'bill.dart';
import 'largest_remainder.dart';

/// One person's part of the bill.
class PersonShare {
  const PersonShare({
    required this.personId,
    required this.isException,
    required this.beforeDeposit,
    required this.deposit,
  });

  final String personId;

  /// True when this person pays 0 (e.g. a birthday).
  final bool isException;

  /// Share in whole EGP, before their own deposit is taken off.
  final Money beforeDeposit;

  /// Deposit this person has already paid.
  final Money deposit;

  /// What is left for this person to pay. Negative would mean the venue
  /// owes them money (their deposit was bigger than their share).
  Money get toPay => beforeDeposit - deposit;

  /// What the venue gives this person back when their deposit was bigger
  /// than their share (#38); zero otherwise.
  Money get owedBack => toPay.isNegative ? -toPay : Money.zero;
}

/// What the members still pay the venue: the positive shares only (#38).
Money toCollect(Iterable<PersonShare> shares) => Money.sum([
  for (final s in shares)
    if (s.toPay.isPositive) s.toPay,
]);

/// What the venue gives back to members whose deposit was bigger than
/// their share (#38).
Money toGiveBack(Iterable<PersonShare> shares) =>
    Money.sum([for (final s in shares) s.owedBack]);

/// The result of [splitBill].
class BillSplit {
  const BillSplit({
    required this.subtotal,
    required this.service,
    required this.vat,
    required this.depositsPaid,
    required this.shares,
  });

  final Money subtotal;
  final Money service;
  final Money vat;
  final Money depositsPaid;

  /// One share per person, in the same order as [Bill.personIds].
  final List<PersonShare> shares;

  Money get total => subtotal + service + vat;
  Money get leftToPay => total - depositsPaid;

  /// What the members still pay: never below 0 (#38).
  Money get toCollectTotal => toCollect(shares);

  /// What the venue gives back in total (#38).
  Money get toGiveBackTotal => toGiveBack(shares);

  /// [personId]'s share. Someone not on the bill (e.g. an invitee who
  /// hasn't joined, or who declined) pays nothing.
  PersonShare shareOf(String personId) => shares.firstWhere(
    (share) => share.personId == personId,
    orElse: () => PersonShare(
      personId: personId,
      isException: false,
      beforeDeposit: Money.zero,
      deposit: Money.zero,
    ),
  );
}

/// Splits [bill] following the rules in CLAUDE.md:
///
/// * Each person's item total = their own items + an equal part of the
///   shared items.
/// * Service = [Bill.servicePercent] of the subtotal, VAT = [Bill.vatPercent]
///   of (subtotal + service). Both are rounded to the nearest whole EGP,
///   like on the printed bill.
/// * Service and VAT are split in proportion to each person's item total.
/// * Exceptions pay 0; their part is split equally among the others.
/// * Shares are rounded to whole EGP with the largest-remainder method, so
///   they always add up exactly to the total.
/// * Each person's paid deposit is taken off their own share.
///
/// Item prices and deposits must be whole EGP.
BillSplit splitBill(Bill bill) {
  _validate(bill);

  final people = bill.personIds;
  final n = people.length;

  final subtotal = Money.sum(bill.items.map((item) => item.price));
  final service = _percentToPound(subtotal, bill.servicePercent);
  final vat = _percentToPound(subtotal + service, bill.vatPercent);
  final total = subtotal + service + vat;
  final depositsPaid = Money.sum(people.map(bill.depositOf));

  // weight[i] = n × (person i's item total). Multiplying by n keeps the
  // equal part of the shared items a whole number.
  final shared = Money.sum(
    bill.items.where((item) => item.isShared).map((item) => item.price),
  );
  final weights = [
    for (final id in people)
      Money.sum(
                bill.items
                    .where((item) => item.ownerId == id)
                    .map((item) => item.price),
              ).piastres *
              n +
          shared.piastres,
  ];

  final payers = [
    for (var i = 0; i < n; i++)
      if (!bill.exceptionIds.contains(people[i])) i,
  ];
  final k = payers.length;
  final exceptionWeight = [
    for (var i = 0; i < n; i++)
      if (bill.exceptionIds.contains(people[i])) weights[i],
  ].fold(0, (a, b) => a + b);

  // Exact share of payer i, in pounds:
  //   total × (k × weight[i] + exceptionWeight) / (n × subtotal × k)
  // which is their proportional part plus an equal part of the exceptions'.
  final totalPounds = total.piastres ~/ 100;
  final List<int> roundedPounds;
  if (subtotal.isZero) {
    roundedPounds = List.filled(k, 0);
  } else {
    final denominator = n * subtotal.piastres * k;
    final numerators = [
      for (final i in payers) totalPounds * (k * weights[i] + exceptionWeight),
    ];
    roundedPounds = roundLargestRemainder(numerators, denominator, totalPounds);
  }

  final shares = <PersonShare>[];
  var payerIndex = 0;
  for (var i = 0; i < n; i++) {
    final id = people[i];
    final isException = bill.exceptionIds.contains(id);
    shares.add(
      PersonShare(
        personId: id,
        isException: isException,
        beforeDeposit: isException
            ? Money.zero
            : Money.egp(roundedPounds[payerIndex++]),
        deposit: bill.depositOf(id),
      ),
    );
  }

  return BillSplit(
    subtotal: subtotal,
    service: service,
    vat: vat,
    depositsPaid: depositsPaid,
    shares: shares,
  );
}

/// [percent] % of [base], rounded to the nearest whole pound (halves up).
/// Example: 12% of 2,140 EGP = 256.80 EGP → 257 EGP.
Money _percentToPound(Money base, int percent) {
  // base × percent / 100 gives piastres; another / 100 gives pounds.
  final pounds = (base.piastres * percent + 5000) ~/ 10000;
  return Money.egp(pounds);
}

void _validate(Bill bill) {
  final people = bill.personIds;
  if (people.isEmpty) {
    throw ArgumentError('A bill needs at least one person.');
  }
  if (people.toSet().length != people.length) {
    throw ArgumentError('Each person can only be on the bill once.');
  }
  for (final item in bill.items) {
    if (item.price.isNegative || !item.price.isWholePounds) {
      throw ArgumentError(
        '"${item.name}" must cost a whole, positive number of EGP.',
      );
    }
    if (item.ownerId != null && !people.contains(item.ownerId)) {
      throw ArgumentError('"${item.name}" belongs to someone not on the bill.');
    }
  }
  for (final entry in bill.depositsPaid.entries) {
    if (!people.contains(entry.key)) {
      throw ArgumentError('Deposit from someone not on the bill.');
    }
    if (entry.value.isNegative || !entry.value.isWholePounds) {
      throw ArgumentError('Deposits must be a whole, positive number of EGP.');
    }
  }
  if (!bill.exceptionIds.every(people.contains)) {
    throw ArgumentError('An exception is for someone not on the bill.');
  }
  if (bill.exceptionIds.length == people.length) {
    throw ArgumentError('At least one person has to pay.');
  }
}
