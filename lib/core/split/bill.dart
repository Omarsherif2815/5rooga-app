import '../money.dart';

/// One line on the bill.
class BillItem {
  const BillItem({required this.name, required this.price, this.ownerId});

  /// A shared item, split equally between everyone at the table.
  const BillItem.shared({required this.name, required this.price})
    : ownerId = null;

  final String name;
  final Money price;

  /// The person who ordered it, or null when it is shared.
  final String? ownerId;

  bool get isShared => ownerId == null;
}

/// Everything needed to split a bill.
class Bill {
  const Bill({
    required this.personIds,
    required this.items,
    this.depositsPaid = const {},
    this.exceptionIds = const {},
    this.servicePercent = 12,
    this.vatPercent = 14,
  });

  /// Everyone at the table, in display order.
  final List<String> personIds;

  final List<BillItem> items;

  /// Deposit each person has already paid. Missing means nothing paid.
  final Map<String, Money> depositsPaid;

  /// People who pay 0 (e.g. a birthday). Their part is split equally
  /// among the others.
  final Set<String> exceptionIds;

  final int servicePercent;
  final int vatPercent;

  Money depositOf(String personId) => depositsPaid[personId] ?? Money.zero;
}
