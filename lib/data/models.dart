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

  /// Position in the group, used to pick their person colour.
  final int colorIndex;
}

/// Where a member's payment stands.
enum PaymentStatus { notPaid, cashPending, paidOnline }

/// A bill for one outing, with who is in it and how they are paying.
class OutingBill {
  const OutingBill({
    required this.outingName,
    required this.venueName,
    required this.date,
    required this.tableLabel,
    required this.members,
    required this.currentUserId,
    required this.bill,
    required this.paymentStatuses,
    required this.exceptionReasons,
    required this.pointsBalance,
    this.exceptionsNote,
  });

  final String outingName;
  final String venueName;
  final DateTime date;
  final String tableLabel;

  /// In display order; same order as [Bill.personIds].
  final List<Member> members;
  final String currentUserId;
  final Bill bill;
  final Map<String, PaymentStatus> paymentStatuses;

  /// Why someone pays 0, e.g. {'omar': 'birthday'}.
  final Map<String, String> exceptionReasons;

  /// The current user's points.
  final int pointsBalance;

  /// Short summary of the exceptions found (e.g. by AI), if any.
  final String? exceptionsNote;

  Member member(String id) => members.firstWhere((m) => m.id == id);

  PaymentStatus statusOf(String id) =>
      paymentStatuses[id] ?? PaymentStatus.notPaid;

  /// "You" for the current user, otherwise their first name.
  String displayName(String id) =>
      id == currentUserId ? 'You' : member(id).name;
}
