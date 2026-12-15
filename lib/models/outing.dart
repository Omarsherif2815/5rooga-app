import '../logic/money.dart';
import '../logic/split.dart';
import 'closed_bill.dart';
import 'json.dart';
import 'member.dart';
import 'menu_item.dart';
import 'venue.dart';

/// Where a member's payment of their share stands.
enum PaymentStatus {
  notPaid,

  /// Paying cash at the venue; the venue has not confirmed it yet.
  cashPending,
  paidOnline,

  /// Cash the venue has confirmed.
  paidCash,

  /// Paid by InstaPay (a bank transfer); the venue has not confirmed it yet.
  instapayPending,

  /// An InstaPay transfer the venue has confirmed.
  paidInstapay;

  bool get isSettled =>
      this == paidOnline || this == paidCash || this == paidInstapay;

  /// Waiting for the venue to confirm (cash or InstaPay).
  bool get isPending => this == cashPending || this == instapayPending;

  /// What this becomes when the venue confirms it.
  PaymentStatus get confirmed => this == instapayPending
      ? paidInstapay
      : this == cashPending
      ? paidCash
      : this;
}

/// One line on the venue's orders board: [quantity] of one dish, ordered
/// by [ownerId] for themselves, or for the table when [shared].
class OrderLine {
  const OrderLine({
    required this.key,
    required this.ownerId,
    required this.dishId,
    required this.quantity,
    required this.shared,
    this.sharers = const {},
  });

  /// Its key in `served` (see [Outing.lineKey]).
  final String key;
  final String ownerId;
  final String dishId;
  final int quantity;
  final bool shared;

  /// Who shares it, the person who added it included; empty when it is
  /// for the whole table (or not shared).
  final Set<String> sharers;
}

/// The steps an outing can go through, in order. Each outing only shows
/// the ones that apply to it (see [Outing.stages]).
enum OutingStage {
  vote('Vote'),
  order('Order'),

  /// The booking request: waiting for the venue's answer (or turned down).
  request('Request'),
  deposits('Deposits'),
  booked('Booked'),
  bill('Bill');

  const OutingStage(this.label);

  /// English label. Kept here so it is easy to translate later.
  final String label;
}

/// The one status stored for each outing (`outings/{id}/status`). The
/// [OutingStage] the screens show is derived from it (see [stage]).
///
/// The order: vote → order → pendingVenue → (the venue accepts) deposits →
/// confirmed. Nobody pays anything before the venue has accepted.
enum OutingStatus {
  vote,
  order,

  /// Planning is done; waiting for the venue to accept the booking.
  pendingVenue,

  /// The venue turned the booking down (see [Outing.rejectReason]).
  rejected,

  /// The venue accepted; everyone pays their deposit (only at a venue that
  /// takes one).
  deposits,
  confirmed,
  billClosed,
  settled,
  cancelled;

  /// The step the screens show for this status.
  OutingStage get stage => switch (this) {
    vote => OutingStage.vote,
    order => OutingStage.order,
    pendingVenue || rejected => OutingStage.request,
    deposits => OutingStage.deposits,
    confirmed || cancelled => OutingStage.booked,
    billClosed || settled => OutingStage.bill,
  };

  /// The organizer can still cancel: any time before the bill is closed.
  bool get canCancel => switch (this) {
    vote || order || deposits || pendingVenue || rejected || confirmed => true,
    billClosed || settled || cancelled => false,
  };

  /// Reads the stored status. Older outings stored a `stage` instead:
  /// `booked` and `bill` become [confirmed], the others keep their name.
  static OutingStatus fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    if (status != null) return enumByName(values, status, confirmed);
    return switch (json['stage']) {
      'vote' => vote,
      'order' => order,
      'deposits' => deposits,
      _ => confirmed,
    };
  }
}

/// One outing: where and when, who is going, votes, orders, deposits,
/// and the bill.
class Outing {
  const Outing({
    required this.id,
    required this.name,
    required this.date,
    required this.organizerId,
    required this.status,
    required this.members,
    required this.currentUserId,
    required this.candidates,
    this.venue,
    this._venueId, // passed as `venueId:`
    this.createdAt,
    this.hasJoined = true,
    this.declined = false,
    this.joinedIds,
    this.declinedIds,
    this.isLive = false,
    this.tableLabel,
    this.rejectReason,
    this.served = const {},
    this.votes = const {},
    this.orders = const {},
    this.sharedOrders = const {},
    this.sharedWith = const {},
    this.shareReplies = const {},
    this.ordersConfirmed = const {},
    this.depositsPaid = const {},
    this.depositsPending = const {},
    this.prepay = const {},
    this.paymentStatuses = const {},
    this.exceptionReasons = const {},
    this.exceptionsNote,
    this.closedBill,
  });

  final String id;
  final String name;

  /// Null while the date is still to be decided.
  final DateTime? date;
  final String organizerId;

  /// Where the outing stands (stored).
  final OutingStatus status;

  /// The step the screens show, derived from [status].
  OutingStage get stage => status.stage;

  /// Everyone invited, in display order (the organizer included).
  final List<Member> members;
  final String currentUserId;

  /// The places to vote on. With one place there is no vote.
  final List<Venue> candidates;

  /// The chosen place; null while the vote is open.
  final Venue? venue;

  final String? _venueId;

  /// The chosen venue's id, stored at the top level for the rules and the
  /// venue's bookings query. Falls back to [venue]'s id.
  String? get venueId => _venueId ?? venue?.id;

  /// When the outing was created; null in the demo fixtures.
  final DateTime? createdAt;

  /// False while this is still an invite the current user hasn't accepted.
  final bool hasJoined;

  /// True when the current user turned the invite down.
  final bool declined;

  /// Everyone who joined or declined, read from the database. Null in the
  /// demo fixtures, where only the current user's own answer is known.
  final Set<String>? joinedIds;
  final Set<String>? declinedIds;

  /// True while the outing is active (shown as a "Live" chip).
  final bool isLive;

  /// Shown on the bill once the venue gives a table, e.g. "table 7".
  final String? tableLabel;

  /// Why the venue turned the booking down. Only meaningful while the
  /// status is [OutingStatus.rejected].
  final String? rejectReason;

  /// Order lines the venue has served: `uid~dishId` for someone's own
  /// line, or `shared~uid~dishId`.
  final Set<String> served;

  /// Member id → the venue id they voted for.
  final Map<String, String> votes;

  /// Member id → (menu item id → quantity) for their own items.
  final Map<String, Map<String, int>> orders;

  /// Member id → (menu item id → quantity) for shared items they added.
  final Map<String, Map<String, int>> sharedOrders;

  /// Member id → (menu item id → the other members they share it with),
  /// for shared items meant for some people only. A shared item missing
  /// here is for the whole table.
  final Map<String, Map<String, Set<String>>> sharedWith;

  /// Member id → (`adder~dishId` → true when they accepted to share that
  /// dish, false when they declined). Someone pays part of a shared dish
  /// only after accepting it ([shareKey]).
  final Map<String, Map<String, bool>> shareReplies;

  /// Members who have confirmed their order.
  final Set<String> ordersConfirmed;

  /// Members who have paid their deposit (or, at a venue that takes full
  /// payment, their whole pre-order share).
  final Set<String> depositsPaid;

  /// Members who say they sent their deposit (or full share) by InstaPay;
  /// "InstaPay pending" until the venue confirms it and moves them to
  /// [depositsPaid] (change #29). Stored at `depositsPending/{uid}`.
  final Set<String> depositsPending;

  /// At a venue that takes full payment: what each person going pays
  /// before the booking, frozen when the venue accepts (see
  /// [fullPrepayments]). Stored at `prepay/{uid}` in piastres.
  final Map<String, Money> prepay;
  final Map<String, PaymentStatus> paymentStatuses;

  /// Why someone pays 0, e.g. {'omar': 'Birthday'}.
  final Map<String, String> exceptionReasons;

  /// Short summary of the exceptions found (e.g. by AI), if any.
  final String? exceptionsNote;

  /// The bill as the organizer closed it (from `billClosed` on). What
  /// everyone pays comes from here.
  final ClosedBill? closedBill;

  /// Reads an outing stored at `outings/{id}`, as seen by [currentUserId].
  ///
  /// Lists are stored by id with a `position`, sets as `{id: true}`, and
  /// money as piastres. Who joined or declined is stored per member.
  factory Outing.fromJson(
    String id,
    Map<String, dynamic> json, {
    required String currentUserId,
  }) {
    final venueJson = jsonMap(json['venue']);
    final date = json['date'] as String?;
    final createdAt = json['createdAt'] as String?;
    final joined = idSetFromJson(json['joined']);
    final declined = idSetFromJson(json['declined']);
    final closedBill = jsonMap(json['closedBill']);
    return Outing(
      id: id,
      name: json['name'] as String? ?? '',
      date: date == null ? null : DateTime.parse(date),
      organizerId: json['organizerId'] as String? ?? '',
      status: OutingStatus.fromJson(json),
      members: [
        for (final e in byPosition(json['members']))
          Member.fromJson(e.key, e.value),
      ],
      currentUserId: currentUserId,
      candidates: [
        for (final e in byPosition(json['candidates']))
          Venue.fromFullJson(e.key, e.value),
      ],
      venue: venueJson.isEmpty
          ? null
          : Venue.fromFullJson(venueJson['id'] as String? ?? '', venueJson),
      venueId: json['venueId'] as String?,
      createdAt: createdAt == null ? null : DateTime.parse(createdAt),
      hasJoined: joined.contains(currentUserId),
      declined: declined.contains(currentUserId),
      joinedIds: joined,
      declinedIds: declined,
      isLive: json['isLive'] as bool? ?? false,
      tableLabel: json['tableLabel'] as String?,
      rejectReason: json['rejectReason'] as String?,
      served: idSetFromJson(json['served']),
      votes: stringMapFromJson(json['votes']),
      orders: countsFromJson(json['orders']),
      sharedOrders: countsFromJson(json['sharedOrders']),
      shareReplies: {
        for (final byMember in jsonMap(json['shareReplies']).entries)
          byMember.key: {
            for (final reply in jsonMap(byMember.value).entries)
              if (reply.value is bool) reply.key: reply.value as bool,
          },
      },
      sharedWith: {
        for (final byMember in jsonMap(json['sharedWith']).entries)
          byMember.key: {
            for (final dish in jsonMap(byMember.value).entries)
              dish.key: idSetFromJson(dish.value),
          },
      },
      ordersConfirmed: idSetFromJson(json['ordersConfirmed']),
      depositsPaid: idSetFromJson(json['depositsPaid']),
      depositsPending: idSetFromJson(json['depositsPending']),
      prepay: {
        for (final e in jsonMap(json['prepay']).entries)
          if (e.value is num) e.key: Money((e.value as num).toInt()),
      },
      paymentStatuses: {
        for (final e in jsonMap(json['paymentStatuses']).entries)
          e.key: enumByName(
            PaymentStatus.values,
            e.value,
            PaymentStatus.notPaid,
          ),
      },
      exceptionReasons: stringMapFromJson(json['exceptionReasons']),
      exceptionsNote: json['exceptionsNote'] as String?,
      closedBill: closedBill.isEmpty ? null : ClosedBill.fromJson(closedBill),
    );
  }

  /// The new outing for `outings/{id}`. Used only to create it; every
  /// later change is a narrow write of its own. Empty sets are left out
  /// (the database drops them anyway), and so are `served`, `closedBill`
  /// and everything the backend writes.
  Map<String, dynamic> toJson() {
    final joined = joinedIds ?? {if (hasJoined) currentUserId};
    final declinedSet = declinedIds ?? {if (declined) currentUserId};
    return {
      'name': name,
      'date': ?date?.toIso8601String(),
      'organizerId': organizerId,
      'createdAt': ?createdAt?.toIso8601String(),
      'status': status.name,
      'venueId': ?venueId,
      'members': {
        for (final (i, m) in members.indexed)
          m.id: {...m.toJson(), 'position': i},
      },
      if (candidates.isNotEmpty)
        'candidates': {
          for (final (i, v) in candidates.indexed)
            v.id: {...v.toFullJson(), 'position': i},
        },
      if (venue case final v?) 'venue': {...v.toFullJson(), 'id': v.id},
      if (joined.isNotEmpty) 'joined': idSetToJson(joined),
      if (declinedSet.isNotEmpty) 'declined': idSetToJson(declinedSet),
      if (isLive) 'isLive': true,
      'tableLabel': ?tableLabel,
      'rejectReason': ?rejectReason,
      if (votes.isNotEmpty) 'votes': votes,
      if (orders.isNotEmpty) 'orders': orders,
      if (sharedOrders.isNotEmpty) 'sharedOrders': sharedOrders,
      if (shareReplies.isNotEmpty) 'shareReplies': shareReplies,
      if (sharedWith.isNotEmpty)
        'sharedWith': {
          for (final byMember in sharedWith.entries)
            byMember.key: {
              for (final dish in byMember.value.entries)
                dish.key: idSetToJson(dish.value),
            },
        },
      if (ordersConfirmed.isNotEmpty)
        'ordersConfirmed': idSetToJson(ordersConfirmed),
      if (depositsPaid.isNotEmpty) 'depositsPaid': idSetToJson(depositsPaid),
      if (depositsPending.isNotEmpty)
        'depositsPending': idSetToJson(depositsPending),
      if (paymentStatuses.isNotEmpty)
        'paymentStatuses': {
          for (final e in paymentStatuses.entries) e.key: e.value.name,
        },
      if (exceptionReasons.isNotEmpty) 'exceptionReasons': exceptionReasons,
      'exceptionsNote': ?exceptionsNote,
    };
  }

  // ---- Places ----

  bool get isVoting => stage == OutingStage.vote;

  /// The venue the outing is (or will most likely be) at.
  Venue get likelyVenue => venue ?? leadingVenue;

  String get venueName => venue?.name ?? '${candidates.length} places';
  String get venueArea => venue?.area ?? 'voting';

  /// The votes that count: only people going ([goingIds]). Someone who
  /// declined, or hasn't answered the invite, may have voted, but doesn't
  /// decide where everyone else goes.
  Map<String, String> get goingVotes {
    final going = goingIds.toSet();
    return {
      for (final e in votes.entries)
        if (going.contains(e.key)) e.key: e.value,
    };
  }

  /// How many people going voted for [venueId].
  int votesFor(String venueId) =>
      goingVotes.values.where((v) => v == venueId).length;

  /// The place with the most votes from people going. On a tie, the
  /// organizer's vote decides, otherwise the first in the list.
  Venue get leadingVenue {
    final counted = goingVotes;
    int count(Venue c) => counted.values.where((v) => v == c.id).length;
    final most = candidates.map(count).fold(0, (a, b) => a > b ? a : b);
    final tied = [
      for (final c in candidates)
        if (count(c) == most) c,
    ];
    final organizerPick = counted[organizerId];
    return tied.firstWhere(
      (c) => c.id == organizerPick,
      orElse: () => tied.first,
    );
  }

  // ---- Steps ----

  /// The steps that apply to this outing, in order.
  List<OutingStage> get stages {
    final place = likelyVenue;
    return [
      if (candidates.length > 1) OutingStage.vote,
      if (place.needsPreorder) OutingStage.order,
      OutingStage.request,
      if (place.paysBefore) OutingStage.deposits,
      OutingStage.booked,
      OutingStage.bill,
    ];
  }

  /// The step after [from] that applies to this outing.
  OutingStage nextStage(OutingStage from) {
    final list = stages;
    final i = list.indexOf(from);
    return i >= 0 && i < list.length - 1 ? list[i + 1] : from;
  }

  // ---- People ----

  /// The member with [id]. Someone removed or unknown reads as "Someone"
  /// instead of throwing.
  Member member(String id) => members.firstWhere(
    (m) => m.id == id,
    orElse: () => Member(id: id, name: 'Someone', colorIndex: 0),
  );

  /// Who is going, in display order. The bill, the counts on the screens
  /// ("2 of 3 ordered") and the organizer's own "move on" checks use this,
  /// so someone who declined or hasn't answered never gets a share.
  ///
  /// From the database: the organizer and everyone who joined, minus anyone
  /// who declined. In the demo fixtures (no [joinedIds]): every member,
  /// except the current user if they declined.
  List<String> get goingIds {
    final joined = joinedIds;
    if (joined == null) {
      return [
        for (final m in members)
          if (!(m.id == currentUserId && declined)) m.id,
      ];
    }
    final out = declinedIds ?? const <String>{};
    return [
      for (final m in members)
        if ((m.id == organizerId || joined.contains(m.id)) &&
            !out.contains(m.id))
          m.id,
    ];
  }

  /// The members in [goingIds], in display order.
  List<Member> get goingMembers {
    final going = goingIds.toSet();
    return [
      for (final m in members)
        if (going.contains(m.id)) m,
    ];
  }

  /// True when the current user is going (so they have a share).
  bool get isGoing => goingIds.contains(currentUserId);

  /// Who a step waits for before it finishes by itself: everyone who hasn't
  /// declined, so invitees who haven't answered yet block it too. Otherwise
  /// the organizer's own order or deposit would finish the step before the
  /// friends have even opened the invite, and they could never catch up.
  /// The organizer can still move on without them once everyone in
  /// [goingIds] is done. In the demo fixtures (no [joinedIds]) it is
  /// [goingIds].
  List<String> get awaitedIds {
    if (joinedIds == null) return goingIds;
    final out = declinedIds ?? const <String>{};
    return [
      for (final m in members)
        if (!out.contains(m.id)) m.id,
    ];
  }

  /// How many invitees haven't answered yet (always 0 in the demo).
  int get unansweredCount => awaitedIds.length - goingIds.length;

  bool get isOrganizer => organizerId == currentUserId;

  /// True when the current user can change who pays 0: the organizer,
  /// until the bill is closed (the same steps as cancelling; the closed
  /// bill can't change, and the rules refuse it too).
  bool get canEditExceptions => isOrganizer && status.canCancel;

  /// A member's first name (never "You"), e.g. for the venue's screens.
  String nameOf(String id) => member(id).name;

  /// "You" for the current user, otherwise their first name.
  String displayName(String id) =>
      id == currentUserId ? 'You' : member(id).name;

  PaymentStatus statusOf(String id) =>
      paymentStatuses[id] ?? PaymentStatus.notPaid;

  // ---- Orders and money ----

  /// The most of one dish on one order line (own or shared). The database
  /// rules refuse more, so the menu never lets the user go above it.
  static const maxQuantity = 50;

  bool hasConfirmedOrder(String id) => ordersConfirmed.contains(id);

  /// True when [id] has paid what is due before the booking. At a venue
  /// that takes full payment, someone with nothing to pay (e.g. a birthday,
  /// or an invitee who joined after the venue accepted) counts as paid.
  bool hasPaidDeposit(String id) =>
      depositsPaid.contains(id) || (paysInFull && !prepaymentOf(id).isPositive);

  /// True when [id] sent their deposit by InstaPay and the venue hasn't
  /// confirmed it yet.
  bool hasPendingDeposit(String id) =>
      depositsPending.contains(id) && !hasPaidDeposit(id);

  /// True when everyone pays their whole pre-order share before the
  /// booking (change #28), instead of a fixed deposit.
  bool get paysInFull => likelyVenue.paysInFull;

  /// The fixed deposit per person; zero when the venue takes none.
  Money get depositAmount =>
      likelyVenue.needsDeposit ? likelyVenue.deposit : Money.zero;

  /// What [id] pays before the booking: the deposit, or at a venue that
  /// takes full payment their frozen pre-order share ([prepay]).
  Money prepaymentOf(String id) =>
      paysInFull ? (prepay[id] ?? Money.zero) : depositAmount;

  /// Deposits paid by the people going (the ones the bill takes off).
  Money get depositsCollected => Money.sum([
    for (final id in goingIds)
      if (depositsPaid.contains(id)) prepaymentOf(id),
  ]);
  Money get depositsTotal => Money.sum(goingIds.map(prepaymentOf));

  /// Everyone's whole share of the pre-order as it is now (their items,
  /// their part of shared items, service and VAT, exceptions applied), in
  /// whole EGP. The venue's app freezes it into [prepay] when it accepts a
  /// booking at a venue that takes full payment.
  Map<String, Money> get fullPrepayments {
    final b = bill;
    final split = splitBill(
      Bill(
        personIds: b.personIds,
        items: b.items,
        exceptionIds: b.exceptionIds,
      ),
    );
    return {for (final s in split.shares) s.personId: s.beforeDeposit};
  }

  /// How many people going have paid their deposit.
  int get depositsPaidCount => goingIds.where(hasPaidDeposit).length;

  /// How many people going have confirmed their order.
  int get ordersConfirmedCount => goingIds.where(hasConfirmedOrder).length;

  /// The bill's lines, built from the orders of everyone going.
  List<BillItem> get items {
    final place = venue;
    if (place == null) return const [];
    final going = goingIds;
    String label(MenuItem m, int qty) => qty > 1 ? '$qty × ${m.name}' : m.name;
    return [
      for (final entry in sharedOrders.entries)
        if (going.contains(entry.key))
          for (final line in entry.value.entries)
            if (line.value > 0)
              BillItem.shared(
                name: label(place.menuItem(line.key), line.value),
                price: place.menuItem(line.key).price * line.value,
                sharedWith: acceptedSharers(entry.key, line.key),
              ),
      for (final id in going)
        for (final line in (orders[id] ?? const <String, int>{}).entries)
          if (line.value > 0)
            BillItem(
              name: label(place.menuItem(line.key), line.value),
              price: place.menuItem(line.key).price * line.value,
              ownerId: id,
            ),
    ];
  }

  /// The key of one order line in [served]: `uid~dishId` for someone's own
  /// dish, or `shared~uid~dishId` for a shared dish they added.
  static String lineKey(String uid, String dishId, {bool shared = false}) =>
      shared ? 'shared~$uid~$dishId' : '$uid~$dishId';

  /// What the kitchen serves: one line per dish per person going, own
  /// dishes first (in member order), then shared ones.
  List<OrderLine> get orderLines {
    final going = goingIds;
    return [
      for (final (byMember, shared) in [(orders, false), (sharedOrders, true)])
        for (final id in going)
          for (final line in (byMember[id] ?? const <String, int>{}).entries)
            if (line.value > 0)
              OrderLine(
                key: lineKey(id, line.key, shared: shared),
                ownerId: id,
                dishId: line.key,
                quantity: line.value,
                shared: shared,
                sharers: shared ? acceptedSharers(id, line.key) : const {},
              ),
    ];
  }

  /// How many order lines the venue hasn't served yet.
  int get remainingToServe =>
      orderLines.where((line) => !served.contains(line.key)).length;

  /// Total of one member's own items (before service and VAT).
  Money ownOrderTotal(String id) {
    final place = venue;
    if (place == null) return Money.zero;
    return Money.sum([
      for (final line in (orders[id] ?? const <String, int>{}).entries)
        place.menuItem(line.key).price * line.value,
    ]);
  }

  /// The key of [adder]'s shared dish [dishId] in [shareReplies].
  static String shareKey(String adder, String dishId) => '$adder~$dishId';

  /// The people [adder] asks to share the dish [dishId] with (not
  /// [adder]): the ones picked, or everyone else going when it is for the
  /// whole table. [groups] replaces [adder]'s saved picks (the menu passes
  /// the order being edited).
  List<String> askedToShare(
    String adder,
    String dishId, [
    Map<String, Set<String>>? groups,
  ]) {
    final picked = (groups ?? sharedWith[adder])?[dishId] ?? const {};
    return [
      for (final id in goingIds)
        if (id != adder && (picked.isEmpty || picked.contains(id))) id,
    ];
  }

  /// [id]'s answer to sharing [adder]'s dish [dishId]: true (accepted),
  /// false (declined) or null (not answered yet).
  bool? shareReplyOf(String id, String adder, String dishId) =>
      shareReplies[id]?[shareKey(adder, dishId)];

  /// Who pays [adder]'s shared dish [dishId] now: [adder] and the people
  /// asked who accepted.
  Set<String> acceptedSharers(String adder, String dishId) => {
    adder,
    for (final id in askedToShare(adder, dishId))
      if (shareReplyOf(id, adder, dishId) ?? false) id,
  };

  /// The people asked who haven't answered yet.
  List<String> waitingToShare(String adder, String dishId) => [
    for (final id in askedToShare(adder, dishId))
      if (shareReplyOf(id, adder, dishId) == null) id,
  ];

  /// Who splits [adder]'s shared dish [dishId], [adder] first: the people
  /// who accepted, or, with [ifAccepted] (the menu's estimate), everyone
  /// asked as if they all accept.
  List<String> sharersOf(
    String adder,
    String dishId, [
    Map<String, Set<String>>? groups,
    bool ifAccepted = false,
  ]) {
    final accepted = acceptedSharers(adder, dishId);
    return [
      adder,
      for (final id in askedToShare(adder, dishId, groups))
        if (ifAccepted || accepted.contains(id)) id,
    ];
  }

  /// "Shared by everyone", "Shared with Sara, Ali", plus who still has to
  /// accept, e.g. "Shared with Sara · Ali hasn't accepted yet".
  String sharedLabel(
    String adder,
    String dishId, [
    Map<String, Set<String>>? groups,
  ]) {
    String names(Iterable<String> ids) =>
        [for (final id in ids) id == currentUserId ? 'you' : displayName(id)]
            .join(', ');
    final asked = askedToShare(adder, dishId, groups);
    final waiting = [
      for (final id in asked)
        if (shareReplyOf(id, adder, dishId) == null) id,
    ];
    final accepted = sharersOf(adder, dishId);
    final everyone =
        ((groups ?? sharedWith[adder])?[dishId] ?? const {}).isEmpty;
    final String who;
    if (everyone && waiting.isEmpty && accepted.length == goingIds.length) {
      who = 'Shared by everyone';
    } else if (accepted.length > 1) {
      who = 'Shared with ${names(accepted)}';
    } else {
      who = everyone ? 'For the table' : 'To share with ${names(asked)}';
    }
    if (waiting.isEmpty) return who;
    if (accepted.length == 1) return '$who · waiting for them to accept';
    final verb = waiting.length == 1 ? "hasn't" : "haven't";
    return '$who · ${names(waiting)} $verb accepted yet';
  }

  /// Shared dishes the current user was asked to share and hasn't answered:
  /// (who added it, the dish, how many).
  List<({String adder, String dishId, int quantity})> get shareRequests {
    final me = currentUserId;
    return [
      for (final adder in goingIds)
        if (adder != me)
          for (final line
              in (sharedOrders[adder] ?? const <String, int>{}).entries)
            if (line.value > 0 &&
                askedToShare(adder, line.key).contains(me) &&
                shareReplyOf(me, adder, line.key) == null)
              (adder: adder, dishId: line.key, quantity: line.value),
    ];
  }

  /// [id]'s part of the shared dishes the others going added (before
  /// service and VAT): an equal part of each one [id] shares.
  Money sharedPartFromOthers(String id) {
    final place = venue;
    if (place == null) return Money.zero;
    var part = 0;
    for (final member in goingIds) {
      if (member == id) continue;
      for (final line
          in (sharedOrders[member] ?? const <String, int>{}).entries) {
        final sharers = sharersOf(member, line.key);
        if (sharers.contains(id)) {
          part +=
              (place.menuItem(line.key).price * line.value).piastres ~/
              sharers.length;
        }
      }
    }
    return Money(part);
  }

  /// [id]'s own items plus an equal part of each shared dish they share
  /// (before service and VAT): what their order comes to so far.
  Money orderPartOf(String id) {
    final place = venue;
    if (place == null) return Money.zero;
    var mine = 0;
    for (final line in (sharedOrders[id] ?? const <String, int>{}).entries) {
      mine +=
          (place.menuItem(line.key).price * line.value).piastres ~/
          sharersOf(id, line.key).length;
    }
    return ownOrderTotal(id) + Money(mine) + sharedPartFromOthers(id);
  }

  /// The bill to split, built from the items, deposits and exceptions of
  /// everyone going. Someone who isn't going has no share (see
  /// `BillSplit.shareOf`). If the people who pay 0 would be everyone going
  /// (e.g. the only payer left the outing), nobody pays 0, because at least
  /// one person has to pay.
  Bill get bill {
    final going = goingIds;
    final exceptions = {
      for (final id in exceptionReasons.keys)
        if (going.contains(id)) id,
    };
    return Bill(
      personIds: going,
      items: items,
      depositsPaid: {
        for (final id in depositsPaid)
          if (going.contains(id)) id: prepaymentOf(id),
      },
      exceptionIds: exceptions.length < going.length
          ? exceptions
          : const <String>{},
    );
  }

  /// Everyone's share: the closed bill's snapshot once there is one,
  /// otherwise the split as it is now.
  List<PersonShare> get shares =>
      closedBill?.shares.values.toList() ?? splitBill(bill).shares;

  /// True when everyone with something to pay has paid it (online, or cash
  /// the venue confirmed). Someone with nothing to pay (an exception, or a
  /// deposit that covers it) counts as paid.
  bool get everyonePaid => shares.every(
    (s) => !s.toPay.isPositive || statusOf(s.personId).isSettled,
  );

  Outing copyWith({
    OutingStatus? status,
    Venue? venue,
    String? venueId,
    bool? hasJoined,
    bool? declined,
    Map<String, String>? votes,
    Map<String, Map<String, int>>? orders,
    Map<String, Map<String, int>>? sharedOrders,
    Map<String, Map<String, Set<String>>>? sharedWith,
    Map<String, Map<String, bool>>? shareReplies,
    Set<String>? ordersConfirmed,
    Set<String>? depositsPaid,
    Set<String>? depositsPending,
    Map<String, Money>? prepay,
    Map<String, PaymentStatus>? paymentStatuses,
    DateTime? date,
    bool clearDate = false,
    List<Member>? members,
    Map<String, String>? exceptionReasons,
    String? exceptionsNote,
    bool clearExceptionsNote = false,
    bool? isLive,
    String? tableLabel,
    String? rejectReason,
    bool clearRejectReason = false,
    Set<String>? served,
    ClosedBill? closedBill,
  }) {
    // Keeps the full joined/declined sets (when known) in step with the
    // current user's own answer.
    Set<String>? withMe(Set<String>? ids, bool? isIn) {
      if (ids == null || isIn == null) return ids;
      return isIn ? {...ids, currentUserId} : ({...ids}..remove(currentUserId));
    }

    return Outing(
      id: id,
      name: name,
      date: clearDate ? null : (date ?? this.date),
      organizerId: organizerId,
      status: status ?? this.status,
      members: members ?? this.members,
      currentUserId: currentUserId,
      candidates: candidates,
      venue: venue ?? this.venue,
      venueId: venueId ?? _venueId,
      createdAt: createdAt,
      hasJoined: hasJoined ?? this.hasJoined,
      declined: declined ?? this.declined,
      joinedIds: withMe(joinedIds, hasJoined),
      declinedIds: withMe(declinedIds, declined),
      isLive: isLive ?? this.isLive,
      tableLabel: tableLabel ?? this.tableLabel,
      rejectReason: clearRejectReason
          ? null
          : (rejectReason ?? this.rejectReason),
      served: served ?? this.served,
      votes: votes ?? this.votes,
      orders: orders ?? this.orders,
      sharedOrders: sharedOrders ?? this.sharedOrders,
      sharedWith: sharedWith ?? this.sharedWith,
      shareReplies: shareReplies ?? this.shareReplies,
      ordersConfirmed: ordersConfirmed ?? this.ordersConfirmed,
      depositsPaid: depositsPaid ?? this.depositsPaid,
      depositsPending: depositsPending ?? this.depositsPending,
      prepay: prepay ?? this.prepay,
      paymentStatuses: paymentStatuses ?? this.paymentStatuses,
      exceptionReasons: exceptionReasons ?? this.exceptionReasons,
      exceptionsNote: clearExceptionsNote
          ? null
          : (exceptionsNote ?? this.exceptionsNote),
      closedBill: closedBill ?? this.closedBill,
    );
  }
}
