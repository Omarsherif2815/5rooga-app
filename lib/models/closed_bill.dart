import '../logic/money.dart';
import '../logic/split.dart';
import 'json.dart';

/// The bill as it was when the organizer closed it, stored at
/// `outings/{id}/closedBill`. It is written once, together with the status
/// `billClosed`, and never changes after that: what everyone pays (and what
/// the backend charges) comes from here, not from the live orders.
///
/// Money is stored as piastres, like everywhere else.
class ClosedBill {
  const ClosedBill({
    required this.closedAt,
    required this.subtotal,
    required this.service,
    required this.vat,
    required this.depositsPaid,
    required this.leftToPay,
    required this.shares,
  });

  /// A snapshot of [split], taken at [closedAt].
  factory ClosedBill.fromSplit(BillSplit split, {required DateTime closedAt}) =>
      ClosedBill(
        closedAt: closedAt,
        subtotal: split.subtotal,
        service: split.service,
        vat: split.vat,
        depositsPaid: split.depositsPaid,
        leftToPay: split.leftToPay,
        shares: {for (final s in split.shares) s.personId: s},
      );

  final DateTime closedAt;
  final Money subtotal;
  final Money service;
  final Money vat;
  final Money depositsPaid;
  final Money leftToPay;

  /// Member id → their share.
  final Map<String, PersonShare> shares;

  /// What [uid] has left to pay (0 when they have no share).
  Money toPayOf(String uid) => shares[uid]?.toPay ?? Money.zero;

  factory ClosedBill.fromJson(Map<String, dynamic> json) {
    Money money(Object? value) => Money((value as num?)?.toInt() ?? 0);
    return ClosedBill(
      closedAt: DateTime.parse(json['closedAt'] as String),
      subtotal: money(json['subtotal']),
      service: money(json['service']),
      vat: money(json['vat']),
      depositsPaid: money(json['depositsPaid']),
      leftToPay: money(json['leftToPay']),
      shares: {
        for (final e in jsonMap(json['shares']).entries)
          e.key: PersonShare(
            personId: e.key,
            isException: jsonMap(e.value)['isException'] == true,
            beforeDeposit: money(jsonMap(e.value)['beforeDeposit']),
            deposit: money(jsonMap(e.value)['deposit']),
          ),
      },
    );
  }

  /// `toPay` is stored too, so the backend can read it without redoing the
  /// sum.
  Map<String, dynamic> toJson() => {
    'closedAt': closedAt.toIso8601String(),
    'subtotal': subtotal.piastres,
    'service': service.piastres,
    'vat': vat.piastres,
    'depositsPaid': depositsPaid.piastres,
    'leftToPay': leftToPay.piastres,
    'shares': {
      for (final s in shares.values)
        s.personId: {
          'beforeDeposit': s.beforeDeposit.piastres,
          'deposit': s.deposit.piastres,
          'toPay': s.toPay.piastres,
          'isException': s.isException,
        },
    },
  };
}
