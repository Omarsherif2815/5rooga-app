import '../models/models.dart';
import '../logic/money.dart';

/// The database writes for each outing action, as path maps for one
/// multi-path `PATCH` of the root (`DbApi.update`).
///
/// After an outing is created it is never written whole: each action
/// changes only the acting person's own leaves (or the organizer's or the
/// venue's), so two phones can't overwrite each other. The rules in
/// `database.rules.json` check every path. A `null` value deletes.
///
/// Pure: no network, so every map is unit-tested.
abstract final class OutingWrites {
  static String _o(String outingId) => 'outings/$outingId';

  /// Creates [outing] and adds it to every member's `userOutings` index, in
  /// one write, so there is never a half-created outing.
  static Map<String, Object?> create(Outing outing) => {
    'outings/${outing.id}': outing.toJson(),
    for (final m in outing.members) 'userOutings/${m.id}/${outing.id}': true,
  };

  /// Organizer: adds [newcomers] to the outing (after the members it
  /// already has) and to their own `userOutings` index. Anyone already in
  /// the outing is skipped.
  static Map<String, Object?> invite(Outing outing, List<Member> newcomers) {
    final known = {for (final m in outing.members) m.id};
    final added = [
      for (final f in newcomers)
        if (known.add(f.id)) f,
    ];
    return {
      for (final (i, f) in added.indexed) ...{
        '${_o(outing.id)}/members/${f.id}': {
          ...f.toJson(),
          'position': outing.members.length + i,
        },
        'userOutings/${f.id}/${outing.id}': true,
      },
    };
  }

  /// [uid] accepts the invite (and takes back a decline).
  static Map<String, Object?> join(String outingId, String uid) => {
    '${_o(outingId)}/joined/$uid': true,
    '${_o(outingId)}/declined/$uid': null,
  };

  /// Undo for [join]: back to an open invite.
  static Map<String, Object?> unjoin(String outingId, String uid) => {
    '${_o(outingId)}/joined/$uid': null,
  };

  /// [uid] turns the invite down (and takes back a join).
  static Map<String, Object?> decline(String outingId, String uid) => {
    '${_o(outingId)}/declined/$uid': true,
    '${_o(outingId)}/joined/$uid': null,
  };

  /// Undo for [decline]: back to an open invite.
  static Map<String, Object?> undecline(String outingId, String uid) => {
    '${_o(outingId)}/declined/$uid': null,
  };

  /// [uid]'s vote; null removes it (undo of a first vote).
  static Map<String, Object?> vote(
    String outingId,
    String uid,
    String? venueId,
  ) => {'${_o(outingId)}/votes/$uid': venueId};

  /// Organizer: closes the vote with [chosen] and moves to [next] (see
  /// [statusAfter]). The venue, its id and the status go in one write,
  /// which the rules require.
  static Map<String, Object?> closeVote(
    String outingId,
    Venue chosen,
    OutingStatus next,
  ) => {
    '${_o(outingId)}/venue': {...chosen.toFullJson(), 'id': chosen.id},
    '${_o(outingId)}/venueId': chosen.id,
    '${_o(outingId)}/status': next.name,
  };

  /// [uid]'s order (own and shared lines, and who each shared line is for
  /// when it isn't the whole table) and its confirmation. The rules
  /// only accept 1 to 50 (`Outing.maxQuantity`) of a dish, so lines with
  /// quantity 0 are left out and bigger ones are cut to 50; an empty order
  /// removes the node.
  static Map<String, Object?> confirmOrder(
    String outingId,
    String uid, {
    required Map<String, int> own,
    required Map<String, int> shared,
    Map<String, Set<String>> sharedWith = const {},
  }) {
    // Who each shared dish is for, when it isn't the whole table.
    final groups = {
      for (final e in sharedWith.entries)
        if (e.value.isNotEmpty && (shared[e.key] ?? 0) > 0)
          e.key: {for (final id in e.value) id: true},
    };
    Map<String, int>? lines(Map<String, int> all) {
      final kept = {
        for (final e in all.entries)
          if (e.value > 0)
            e.key: e.value > Outing.maxQuantity ? Outing.maxQuantity : e.value,
      };
      return kept.isEmpty ? null : kept;
    }

    return {
      '${_o(outingId)}/orders/$uid': lines(own),
      '${_o(outingId)}/sharedOrders/$uid': lines(shared),
      '${_o(outingId)}/sharedWith/$uid': groups.isEmpty ? null : groups,
      '${_o(outingId)}/ordersConfirmed/$uid': true,
    };
  }

  /// [uid] accepts (or declines) sharing [adder]'s dish [dishId].
  static Map<String, Object?> answerShare(
    String outingId,
    String uid,
    String adder,
    String dishId, {
    required bool accept,
  }) => {
    '${_o(outingId)}/shareReplies/$uid/${Outing.shareKey(adder, dishId)}':
        accept,
  };

  /// Moves the outing to [status] (e.g. after the last order, or the
  /// organizer's "Confirm booking"). Deposits are written by the backend.
  /// Writing the status it already has is allowed, so two people finishing
  /// at once is harmless.
  static Map<String, Object?> advance(String outingId, OutingStatus status) => {
    '${_o(outingId)}/status': status.name,
  };

  /// The venue accepts the booking at [venue], optionally with a table,
  /// e.g. "table 7". The outing moves on to the deposits, or straight to
  /// booked when the venue takes none (see [statusAfter]).
  ///
  /// At a venue that takes full payment, [prepay] is everyone's pre-order
  /// share (`Outing.fullPrepayments`), saved so the backend can check each
  /// payment. When nobody has anything to pay, the outing is booked at once.
  static Map<String, Object?> accept(
    String outingId,
    Venue venue, {
    String? tableLabel,
    Map<String, Money> prepay = const {},
  }) {
    final table = tableLabel?.trim() ?? '';
    return {
      '${_o(outingId)}/status': acceptedStatus(venue, prepay).name,
      if (table.isNotEmpty) '${_o(outingId)}/tableLabel': table,
      if (venue.paysInFull && prepay.isNotEmpty)
        '${_o(outingId)}/prepay': {
          for (final e in prepay.entries) e.key: e.value.piastres,
        },
    };
  }

  /// Where the outing goes when the venue accepts: the deposits step (if
  /// the venue takes payment before), otherwise booked. At a venue that
  /// takes full payment with nothing to pay ([prepay] all zero), booked.
  static OutingStatus acceptedStatus(Venue venue, Map<String, Money> prepay) {
    final next = statusAfter(OutingStatus.pendingVenue, venue);
    final nothingDue =
        venue.paysInFull && !prepay.values.any((m) => m.isPositive);
    return nothingDue ? OutingStatus.confirmed : next;
  }

  /// The venue turns the booking down, saying why.
  static Map<String, Object?> reject(String outingId, String reason) => {
    '${_o(outingId)}/status': OutingStatus.rejected.name,
    '${_o(outingId)}/rejectReason': reason.trim(),
  };

  /// Organizer: asks the venue again after a rejection (usually after
  /// changing the date). The old reason goes.
  static Map<String, Object?> askAgain(String outingId) => {
    '${_o(outingId)}/status': OutingStatus.pendingVenue.name,
    '${_o(outingId)}/rejectReason': null,
  };

  /// Organizer: closes the bill. The snapshot and the new status go in one
  /// write, which the rules require (the shares can't change after that).
  static Map<String, Object?> closeBill(String outingId, ClosedBill bill) => {
    '${_o(outingId)}/closedBill': bill.toJson(),
    '${_o(outingId)}/status': OutingStatus.billClosed.name,
  };

  /// [uid] says they sent their deposit (or full share) by InstaPay
  /// ("InstaPay pending" until the venue confirms it, change #29).
  static Map<String, Object?> depositByInstapay(String outingId, String uid) =>
      {'${_o(outingId)}/depositsPending/$uid': true};

  /// The venue has received [memberId]'s InstaPay deposit: it counts as
  /// paid and is no longer pending.
  static Map<String, Object?> confirmDeposit(
    String outingId,
    String memberId,
  ) => {
    '${_o(outingId)}/depositsPaid/$memberId': true,
    '${_o(outingId)}/depositsPending/$memberId': null,
  };

  /// The venue hasn't received [memberId]'s InstaPay deposit: it is no
  /// longer pending, so they can pay it again (card or InstaPay).
  static Map<String, Object?> rejectDeposit(String outingId, String memberId) =>
      {'${_o(outingId)}/depositsPending/$memberId': null};

  /// [uid] will pay their share in cash at the venue ("Cash pending" until
  /// the venue confirms it), or has paid by InstaPay when [instapay]
  /// ("InstaPay pending" until the venue confirms it).
  static Map<String, Object?> chooseCash(
    String outingId,
    String uid, {
    bool instapay = false,
  }) => {
    '${_o(outingId)}/paymentStatuses/$uid': instapay
        ? PaymentStatus.instapayPending.name
        : PaymentStatus.cashPending.name,
  };

  /// The venue has received [memberId]'s cash (or InstaPay transfer when
  /// [instapay]).
  static Map<String, Object?> confirmCash(
    String outingId,
    String memberId, {
    bool instapay = false,
  }) => {
    '${_o(outingId)}/paymentStatuses/$memberId': instapay
        ? PaymentStatus.paidInstapay.name
        : PaymentStatus.paidCash.name,
  };

  /// The venue: everyone has paid, so the outing is settled and no longer live at the venue.
  static Map<String, Object?> settle(String outingId) => {
    '${_o(outingId)}/status': OutingStatus.settled.name,
    '${_o(outingId)}/isLive': false,
  };

  /// The venue marks one order line ([Outing.lineKey]) as served, or takes
  /// it back (null deletes it).
  static Map<String, Object?> markServed(
    String outingId,
    String lineKey,
    bool served,
  ) => {'${_o(outingId)}/served/$lineKey': served ? true : null};

  /// Organizer: cancels the outing.
  static Map<String, Object?> cancel(String outingId) =>
      advance(outingId, OutingStatus.cancelled);

  /// Organizer: sets the date, or clears it with null. Stored as a local
  /// ISO string without a zone, like [Outing.toJson].
  static Map<String, Object?> setDate(String outingId, DateTime? date) => {
    '${_o(outingId)}/date': date?.toIso8601String(),
  };

  /// Organizer: who pays 0 and why, replacing the old list. The [note]
  /// (e.g. the AI's summary) is removed when null.
  static Map<String, Object?> setExceptions(
    String outingId,
    Map<String, String> reasons, {
    String? note,
  }) => {
    '${_o(outingId)}/exceptionReasons': reasons.isEmpty ? null : {...reasons},
    '${_o(outingId)}/exceptionsNote': note,
  };

  /// The first status of a new outing: a vote when there is more than one
  /// place, otherwise the place's first step.
  static OutingStatus firstStatus(List<Venue> places) {
    if (places.length > 1) return OutingStatus.vote;
    return statusAfter(OutingStatus.vote, places.single);
  }

  /// The status after [from] at [venue]: order (if the venue needs a
  /// pre-order), then the booking request to the venue's manager
  /// (`pendingVenue`; every venue has one). Once the venue accepts:
  /// deposits (if it takes a deposit or full payment), then booked (`confirmed`). Nobody
  /// pays before the venue has accepted. Any other status stays as it is.
  static OutingStatus statusAfter(OutingStatus from, Venue venue) {
    final steps = [
      OutingStatus.vote,
      if (venue.needsPreorder) OutingStatus.order,
      OutingStatus.pendingVenue,
      if (venue.paysBefore) OutingStatus.deposits,
      OutingStatus.confirmed,
    ];
    final i = steps.indexOf(from);
    return i < 0 || i == steps.length - 1 ? from : steps[i + 1];
  }
}
