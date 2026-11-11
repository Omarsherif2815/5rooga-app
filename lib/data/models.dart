import '../core/money.dart';
import '../core/split/split.dart';

/// Someone in the group.
class Member {
  const Member({
    required this.id,
    required this.name,
    required this.colorIndex,
  });

  final String id;
  final String name;

  /// Position in the group, used to pick their person colour
  /// (colours repeat after 3).
  final int colorIndex;
}

/// Where a member's payment of their share stands.
enum PaymentStatus { notPaid, cashPending, paidOnline }

/// The stages of an outing, in order.
enum OutingStage {
  planned('Planned'),
  deposits('Deposits'),
  booked('Booked'),
  bill('Bill');

  const OutingStage(this.label);

  /// English label. Kept here so it is easy to translate later.
  final String label;
}

/// One outing: where and when, who is going, deposits, and the bill.
class Outing {
  const Outing({
    required this.name,
    required this.venueName,
    required this.venueArea,
    required this.date,
    required this.tableSize,
    required this.tableLabel,
    required this.organizerId,
    required this.stage,
    required this.isLive,
    required this.members,
    required this.currentUserId,
    required this.depositAmount,
    required this.depositsPaid,
    required this.items,
    required this.paymentStatuses,
    required this.exceptionReasons,
    required this.pointsBalance,
    this.exceptionsNote,
  });

  final String name;
  final String venueName;
  final String venueArea;
  final DateTime date;
  final int tableSize;

  /// Shown on the bill, e.g. "table 7".
  final String tableLabel;
  final String organizerId;
  final OutingStage stage;

  /// True while the outing is active (shown as a "Live" chip).
  final bool isLive;

  /// In display order.
  final List<Member> members;
  final String currentUserId;

  /// Deposit each member pays before the booking.
  final Money depositAmount;

  /// Ids of members who have paid their deposit.
  final Set<String> depositsPaid;

  /// What was ordered (the bill's items).
  final List<BillItem> items;
  final Map<String, PaymentStatus> paymentStatuses;

  /// Why someone pays 0, e.g. {'omar': 'Birthday'}.
  final Map<String, String> exceptionReasons;

  /// Short summary of the exceptions found (e.g. by AI), if any.
  final String? exceptionsNote;

  /// The current user's points.
  final int pointsBalance;

  /// The bill to split, built from the items, deposits and exceptions.
  Bill get bill => Bill(
    personIds: [for (final m in members) m.id],
    items: items,
    depositsPaid: {for (final id in depositsPaid) id: depositAmount},
    exceptionIds: exceptionReasons.keys.toSet(),
  );

  Member member(String id) => members.firstWhere((m) => m.id == id);

  PaymentStatus statusOf(String id) =>
      paymentStatuses[id] ?? PaymentStatus.notPaid;

  bool hasPaidDeposit(String id) => depositsPaid.contains(id);

  Money get depositsCollected => depositAmount * depositsPaid.length;
  Money get depositsTotal => depositAmount * members.length;

  /// "You" for the current user, otherwise their first name.
  String displayName(String id) =>
      id == currentUserId ? 'You' : member(id).name;

  Outing copyWith({Set<String>? depositsPaid}) {
    return Outing(
      name: name,
      venueName: venueName,
      venueArea: venueArea,
      date: date,
      tableSize: tableSize,
      tableLabel: tableLabel,
      organizerId: organizerId,
      stage: stage,
      isLive: isLive,
      members: members,
      currentUserId: currentUserId,
      depositAmount: depositAmount,
      depositsPaid: depositsPaid ?? this.depositsPaid,
      items: items,
      paymentStatuses: paymentStatuses,
      exceptionReasons: exceptionReasons,
      exceptionsNote: exceptionsNote,
      pointsBalance: pointsBalance,
    );
  }
}
