import 'money.dart';
import 'bill.dart';
import 'bill_split.dart';

/// Why one person pays what they pay: the parts that add up to their share.
///
/// Every part is rounded to the piastre; [rounding] is the small
/// difference to the whole-pound share, so the parts always add up exactly
/// to [beforeDeposit].
class ShareBreakdown {
  const ShareBreakdown({
    required this.personId,
    required this.isException,
    required this.ownItems,
    required this.ownItemsTotal,
    required this.sharedPart,
    required this.serviceAndVat,
    required this.exceptionsPart,
    required this.rounding,
    required this.beforeDeposit,
    required this.deposit,
  });

  final String personId;

  /// True when this person pays 0 (e.g. a birthday).
  final bool isException;

  /// The items this person ordered for themselves.
  final List<BillItem> ownItems;
  final Money ownItemsTotal;

  /// Their equal part of the shared items.
  final Money sharedPart;

  /// Their part of service and VAT (in proportion to their items).
  final Money serviceAndVat;

  /// For someone paying: their equal part of what the exceptions don't pay.
  /// For an exception: minus everything above (the group covers it).
  final Money exceptionsPart;

  /// Difference from rounding the share to whole pounds.
  final Money rounding;

  /// The share in whole EGP, before the deposit.
  final Money beforeDeposit;
  final Money deposit;

  Money get toPay => beforeDeposit - deposit;
}

/// Explains [personId]'s share of [bill], using the same rules as
/// [splitBill]. Someone not on the bill gets an all-zero breakdown.
ShareBreakdown explainShare(Bill bill, String personId) {
  final people = bill.personIds;
  if (!people.contains(personId)) {
    return ShareBreakdown(
      personId: personId,
      isException: false,
      ownItems: const [],
      ownItemsTotal: Money.zero,
      sharedPart: Money.zero,
      serviceAndVat: Money.zero,
      exceptionsPart: Money.zero,
      rounding: Money.zero,
      beforeDeposit: Money.zero,
      deposit: Money.zero,
    );
  }
  final split = splitBill(bill);
  final share = split.shareOf(personId);
  final n = people.length;
  final subtotal = split.subtotal.piastres;

  final ownItems = [
    for (final item in bill.items)
      if (item.ownerId == personId) item,
  ];
  final own = Money.sum(ownItems.map((i) => i.price));
  final shared = Money.sum(
    bill.items.where((i) => i.isShared).map((i) => i.price),
  );

  // Same weights as splitBill: n × (own items + equal part of shared).
  int weightOf(String id) =>
      Money.sum(bill.items.where((i) => i.ownerId == id).map((i) => i.price))
              .piastres *
          n +
      shared.piastres;

  final sharedPart = Money(_roundDiv(shared.piastres, n));
  final serviceAndVat = subtotal == 0
      ? Money.zero
      : Money(
          _roundDiv(
            (split.service + split.vat).piastres * weightOf(personId),
            n * subtotal,
          ),
        );
  final itemsAndTax = own + sharedPart + serviceAndVat;

  if (share.isException) {
    return ShareBreakdown(
      personId: personId,
      isException: true,
      ownItems: ownItems,
      ownItemsTotal: own,
      sharedPart: sharedPart,
      serviceAndVat: serviceAndVat,
      exceptionsPart: -itemsAndTax,
      rounding: Money.zero,
      beforeDeposit: Money.zero,
      deposit: share.deposit,
    );
  }

  final payers = people.where((id) => !bill.exceptionIds.contains(id)).length;
  final exceptionWeight = bill.exceptionIds
      .map(weightOf)
      .fold(0, (a, b) => a + b);
  final exceptionsPart = subtotal == 0
      ? Money.zero
      : Money(
          _roundDiv(
            split.total.piastres * exceptionWeight,
            n * subtotal * payers,
          ),
        );

  return ShareBreakdown(
    personId: personId,
    isException: false,
    ownItems: ownItems,
    ownItemsTotal: own,
    sharedPart: sharedPart,
    serviceAndVat: serviceAndVat,
    exceptionsPart: exceptionsPart,
    rounding: share.beforeDeposit - itemsAndTax - exceptionsPart,
    beforeDeposit: share.beforeDeposit,
    deposit: share.deposit,
  );
}

/// a / b rounded to the nearest whole number (halves up). a, b >= 0.
int _roundDiv(int a, int b) => (2 * a + b) ~/ (2 * b);
