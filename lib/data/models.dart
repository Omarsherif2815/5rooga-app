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
enum PaymentStatus {
  notPaid,

  /// Paying cash at the venue; the venue has not confirmed it yet.
  cashPending,
  paidOnline,

  /// Cash the venue has confirmed.
  paidCash;

  bool get isSettled => this == paidOnline || this == paidCash;
}

/// Kinds of places. Labels are English for now.
enum VenueKind {
  restaurant('Restaurant'),
  cafe('Café'),
  padel('Padel court'),
  bowling('Bowling'),
  escapeRoom('Escape room');

  const VenueKind(this.label);
  final String label;
}

/// The sections of a menu, in the order they are shown.
enum MenuSection {
  starters('Starters'),
  mains('Mains'),
  desserts('Desserts'),
  drinks('Drinks');

  const MenuSection(this.label);
  final String label;
}

/// Small labels on a dish. Always shown as text, never colour alone.
enum DishTag {
  spicy('Spicy'),
  vegetarian('Vegetarian'),
  goodToShare('Good to share');

  const DishTag(this.label);
  final String label;
}

/// One thing on a venue's menu.
class MenuItem {
  const MenuItem({
    required this.id,
    required this.name,
    required this.price,
    this.section = MenuSection.mains,
    this.description = '',
    this.tags = const {},
    this.available = true,
    this.photoPath,
  });

  final String id;
  final String name;
  final Money price;
  final MenuSection section;
  final String description;
  final Set<DishTag> tags;

  /// False when the venue marks it sold out for today.
  final bool available;

  /// A photo the venue added, as a file on this phone. Null means no photo
  /// (a placeholder is shown). Moves to cloud storage with the backend.
  final String? photoPath;

  MenuItem copyWith({
    String? name,
    Money? price,
    MenuSection? section,
    String? description,
    Set<DishTag>? tags,
    bool? available,
    String? photoPath,
    bool clearPhoto = false,
  }) {
    return MenuItem(
      id: id,
      name: name ?? this.name,
      price: price ?? this.price,
      section: section ?? this.section,
      description: description ?? this.description,
      tags: tags ?? this.tags,
      available: available ?? this.available,
      photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
    );
  }
}

/// A place the group can go to.
class Venue {
  const Venue({
    required this.id,
    required this.name,
    required this.area,
    required this.kind,
    this.needsPreorder = false,
    this.deposit = Money.zero,
    this.menu = const [],
  });

  final String id;
  final String name;
  final String area;
  final VenueKind kind;

  /// True when everyone orders from the menu before going.
  final bool needsPreorder;

  /// Deposit per person before booking. Zero means no deposit.
  final Money deposit;
  final List<MenuItem> menu;

  bool get needsDeposit => deposit.isPositive;
  bool get hasMenu => menu.isNotEmpty;

  MenuItem menuItem(String id) => menu.firstWhere((m) => m.id == id);

  Venue copyWith({bool? needsPreorder, Money? deposit, List<MenuItem>? menu}) {
    return Venue(
      id: id,
      name: name,
      area: area,
      kind: kind,
      needsPreorder: needsPreorder ?? this.needsPreorder,
      deposit: deposit ?? this.deposit,
      menu: menu ?? this.menu,
    );
  }
}

/// The steps an outing can go through, in order. Each outing only shows
/// the ones that apply to it (see [Outing.stages]).
enum OutingStage {
  vote('Vote'),
  order('Order'),
  deposits('Deposits'),
  booked('Booked'),
  bill('Bill');

  const OutingStage(this.label);

  /// English label. Kept here so it is easy to translate later.
  final String label;
}

/// One outing: where and when, who is going, votes, orders, deposits,
/// and the bill.
class Outing {
  const Outing({
    required this.id,
    required this.name,
    required this.date,
    required this.organizerId,
    required this.stage,
    required this.members,
    required this.currentUserId,
    required this.candidates,
    this.venue,
    this.hasJoined = true,
    this.declined = false,
    this.isLive = false,
    this.tableLabel,
    this.votes = const {},
    this.orders = const {},
    this.sharedOrders = const {},
    this.ordersConfirmed = const {},
    this.depositsPaid = const {},
    this.paymentStatuses = const {},
    this.exceptionReasons = const {},
    this.exceptionsNote,
  });

  final String id;
  final String name;

  /// Null while the date is still to be decided.
  final DateTime? date;
  final String organizerId;
  final OutingStage stage;

  /// Everyone invited, in display order (the organizer included).
  final List<Member> members;
  final String currentUserId;

  /// The places to vote on. With one place there is no vote.
  final List<Venue> candidates;

  /// The chosen place; null while the vote is open.
  final Venue? venue;

  /// False while this is still an invite the current user hasn't accepted.
  final bool hasJoined;

  /// True when the current user turned the invite down.
  final bool declined;

  /// True while the outing is active (shown as a "Live" chip).
  final bool isLive;

  /// Shown on the bill once the venue gives a table, e.g. "table 7".
  final String? tableLabel;

  /// Member id → the venue id they voted for.
  final Map<String, String> votes;

  /// Member id → (menu item id → quantity) for their own items.
  final Map<String, Map<String, int>> orders;

  /// Member id → (menu item id → quantity) for shared items they added.
  final Map<String, Map<String, int>> sharedOrders;

  /// Members who have confirmed their order.
  final Set<String> ordersConfirmed;

  /// Members who have paid their deposit.
  final Set<String> depositsPaid;
  final Map<String, PaymentStatus> paymentStatuses;

  /// Why someone pays 0, e.g. {'omar': 'Birthday'}.
  final Map<String, String> exceptionReasons;

  /// Short summary of the exceptions found (e.g. by AI), if any.
  final String? exceptionsNote;

  // ---- Places ----

  bool get isVoting => stage == OutingStage.vote;

  /// The venue the outing is (or will most likely be) at.
  Venue get likelyVenue => venue ?? leadingVenue;

  String get venueName => venue?.name ?? '${candidates.length} places';
  String get venueArea => venue?.area ?? 'voting';

  int votesFor(String venueId) =>
      votes.values.where((v) => v == venueId).length;

  /// The place with the most votes. On a tie, the organizer's vote decides,
  /// otherwise the first in the list.
  Venue get leadingVenue {
    final most = candidates
        .map((c) => votesFor(c.id))
        .fold(0, (a, b) => a > b ? a : b);
    final tied = [
      for (final c in candidates)
        if (votesFor(c.id) == most) c,
    ];
    final organizerPick = votes[organizerId];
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
      if (place.needsDeposit) OutingStage.deposits,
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

  Member member(String id) => members.firstWhere((m) => m.id == id);

  bool get isOrganizer => organizerId == currentUserId;

  /// A member's first name (never "You"), e.g. for the venue's screens.
  String nameOf(String id) => member(id).name;

  /// "You" for the current user, otherwise their first name.
  String displayName(String id) =>
      id == currentUserId ? 'You' : member(id).name;

  PaymentStatus statusOf(String id) =>
      paymentStatuses[id] ?? PaymentStatus.notPaid;

  // ---- Orders and money ----

  bool hasConfirmedOrder(String id) => ordersConfirmed.contains(id);

  bool hasPaidDeposit(String id) => depositsPaid.contains(id);

  Money get depositAmount => likelyVenue.deposit;
  Money get depositsCollected => depositAmount * depositsPaid.length;
  Money get depositsTotal => depositAmount * members.length;

  /// The bill's lines, built from everyone's orders.
  List<BillItem> get items {
    final place = venue;
    if (place == null) return const [];
    String label(MenuItem m, int qty) => qty > 1 ? '$qty × ${m.name}' : m.name;
    return [
      for (final entry in sharedOrders.entries)
        for (final line in entry.value.entries)
          if (line.value > 0)
            BillItem.shared(
              name: label(place.menuItem(line.key), line.value),
              price: place.menuItem(line.key).price * line.value,
            ),
      for (final m in members)
        for (final line in (orders[m.id] ?? const <String, int>{}).entries)
          if (line.value > 0)
            BillItem(
              name: label(place.menuItem(line.key), line.value),
              price: place.menuItem(line.key).price * line.value,
              ownerId: m.id,
            ),
    ];
  }

  /// Total of one member's own items (before service and VAT).
  Money ownOrderTotal(String id) {
    final place = venue;
    if (place == null) return Money.zero;
    return Money.sum([
      for (final line in (orders[id] ?? const <String, int>{}).entries)
        place.menuItem(line.key).price * line.value,
    ]);
  }

  /// The bill to split, built from the items, deposits and exceptions.
  Bill get bill => Bill(
    personIds: [for (final m in members) m.id],
    items: items,
    depositsPaid: {for (final id in depositsPaid) id: depositAmount},
    exceptionIds: exceptionReasons.keys.toSet(),
  );

  Outing copyWith({
    OutingStage? stage,
    Venue? venue,
    bool? hasJoined,
    bool? declined,
    Map<String, String>? votes,
    Map<String, Map<String, int>>? orders,
    Map<String, Map<String, int>>? sharedOrders,
    Set<String>? ordersConfirmed,
    Set<String>? depositsPaid,
    Map<String, PaymentStatus>? paymentStatuses,
    DateTime? date,
    bool clearDate = false,
    List<Member>? members,
    Map<String, String>? exceptionReasons,
    bool clearExceptionsNote = false,
  }) {
    return Outing(
      id: id,
      name: name,
      date: clearDate ? null : (date ?? this.date),
      organizerId: organizerId,
      stage: stage ?? this.stage,
      members: members ?? this.members,
      currentUserId: currentUserId,
      candidates: candidates,
      venue: venue ?? this.venue,
      hasJoined: hasJoined ?? this.hasJoined,
      declined: declined ?? this.declined,
      isLive: isLive,
      tableLabel: tableLabel,
      votes: votes ?? this.votes,
      orders: orders ?? this.orders,
      sharedOrders: sharedOrders ?? this.sharedOrders,
      ordersConfirmed: ordersConfirmed ?? this.ordersConfirmed,
      depositsPaid: depositsPaid ?? this.depositsPaid,
      paymentStatuses: paymentStatuses ?? this.paymentStatuses,
      exceptionReasons: exceptionReasons ?? this.exceptionReasons,
      exceptionsNote: clearExceptionsNote ? null : exceptionsNote,
    );
  }
}
