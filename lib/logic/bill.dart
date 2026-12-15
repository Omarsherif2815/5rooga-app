import 'money.dart';

/// One line on the bill.
class BillItem {
  const BillItem({required this.name, required this.price, this.ownerId})
    : sharedWith = const {};

  /// A shared item, split equally between the people in [sharedWith], or
  /// between everyone at the table when [sharedWith] is empty.
  const BillItem.shared({
    required this.name,
    required this.price,
    this.sharedWith = const {},
  }) : ownerId = null;

  final String name;
  final Money price;

  /// The person who ordered it, or null when it is shared.
  final String? ownerId;

  /// Who shares it (shared items only). Empty means the whole table.
  final Set<String> sharedWith;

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

  /// The people who split the shared [item]: the ones in its `sharedWith`
  /// who are on the bill, or everyone when that leaves nobody.
  List<String> sharersOf(BillItem item) {
    final some = personIds.where(item.sharedWith.contains).toList();
    return some.isEmpty ? personIds : some;
  }

  /// A whole number that every group size divides (the least common
  /// multiple of the group sizes). Weights are multiplied by it so an
  /// equal part of a shared item is always a whole number.
  int get weightScale {
    var scale = personIds.length;
    for (final item in items) {
      if (item.isShared) scale = _lcm(scale, sharersOf(item).length);
    }
    return scale;
  }

  /// [weightScale] × (person [id]'s own items + their equal part of the
  /// shared items they share), in piastres.
  int weightOf(String id) {
    final scale = weightScale;
    var weight = 0;
    for (final item in items) {
      if (item.ownerId == id) {
        weight += item.price.piastres * scale;
      } else if (item.isShared) {
        final sharers = sharersOf(item);
        if (sharers.contains(id)) {
          weight += item.price.piastres * (scale ~/ sharers.length);
        }
      }
    }
    return weight;
  }
}

int _gcd(int a, int b) => b == 0 ? a : _gcd(b, a % b);
int _lcm(int a, int b) => a ~/ _gcd(a, b) * b;
