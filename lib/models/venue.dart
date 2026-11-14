import '../logic/hours.dart';
import '../logic/money.dart';
import 'json.dart';
import 'menu_item.dart';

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

/// What guests pay before the booking is final (change #28). Stored at
/// `venues/{id}/paymentPolicy` by [name].
enum PaymentPolicy {
  /// Nothing before: everyone pays the bill at the end.
  none('Pay at the venue'),

  /// A fixed amount per person ([Venue.deposit]) once the venue accepts.
  deposit('Deposit'),

  /// Each person pays their whole share of the pre-order once the venue
  /// accepts. Only extras ordered at the table are left at the end.
  full('Full payment');

  const PaymentPolicy(this.label);
  final String label;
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
    this.lat,
    this.lng,
    this.photoUrl,
    this.hours,
    this.instapay,
    this._paymentPolicy, // passed as `paymentPolicy:`
  });

  final String id;
  final String name;
  final String area;
  final VenueKind kind;

  /// True when everyone orders from the menu before going.
  final bool needsPreorder;

  /// Deposit per person, paid once the venue accepts the booking. Zero
  /// means no deposit.
  final Money deposit;
  final List<MenuItem> menu;

  /// Where the venue is, for "Near me". Null when the venue hasn't set it.
  final double? lat;
  final double? lng;

  /// An optional cover photo (an `https://` URL).
  final String? photoUrl;

  /// Working hours by day key ("mon" .. "sun"); a missing day is closed.
  /// Null when the venue hasn't set them (then it counts as always open).
  final Map<String, DayHours>? hours;

  /// Where members send an InstaPay transfer (e.g. "cafenile@instapay" or
  /// a phone number). Null when the venue hasn't set one.
  final String? instapay;

  final PaymentPolicy? _paymentPolicy;

  /// What guests pay before the booking. Venues saved before change #28
  /// have none stored: a deposit then means [PaymentPolicy.deposit].
  PaymentPolicy get paymentPolicy =>
      _paymentPolicy ??
      (deposit.isPositive ? PaymentPolicy.deposit : PaymentPolicy.none);

  /// True when the venue is open at [time] (see [isOpenAt]).
  bool isOpen(DateTime time) => isOpenAt(hours, time);

  /// True when everyone pays [deposit] once the venue accepts.
  bool get needsDeposit =>
      paymentPolicy == PaymentPolicy.deposit && deposit.isPositive;

  /// True when everyone pays their whole pre-order share once the venue
  /// accepts. Without a pre-order there is nothing to pay before.
  bool get paysInFull => paymentPolicy == PaymentPolicy.full && needsPreorder;

  /// True when guests pay something after the venue accepts and before
  /// the outing is booked (the outing's "Deposits" step).
  bool get paysBefore => needsDeposit || paysInFull;

  /// The policy in a few words, for Explore and New outing.
  String get policyLabel => needsDeposit
      ? '${deposit.format()} deposit'
      : paysInFull
      ? 'Pay in full before'
      : 'Pay at the venue';
  bool get hasMenu => menu.isNotEmpty;

  MenuItem menuItem(String id) => menu.firstWhere((m) => m.id == id);

  /// How pricey the venue is: 1 (Budget), 2 (Mid) or 3 (Treat). Uses the
  /// average menu price, or the deposit when there is no menu.
  int get priceLevel {
    final piastres = hasMenu
        ? menu.fold(0, (sum, m) => sum + m.price.piastres) ~/ menu.length
        : deposit.piastres;
    if (piastres < const Money.egp(100).piastres) return 1;
    if (piastres < const Money.egp(200).piastres) return 2;
    return 3;
  }

  /// Reads a venue stored at `venues/{id}`. Its menu is stored apart, at
  /// `menus/{id}`, and passed in as [menu] (see [menuFromJson]).
  factory Venue.fromJson(
    String id,
    Map<String, dynamic> json, {
    List<MenuItem> menu = const [],
  }) {
    return Venue(
      id: id,
      name: json['name'] as String? ?? '',
      area: json['area'] as String? ?? '',
      kind: enumByName(VenueKind.values, json['kind'], VenueKind.restaurant),
      needsPreorder: json['needsPreorder'] as bool? ?? false,
      deposit: Money((json['deposit'] as num?)?.toInt() ?? 0),
      menu: menu,
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
      photoUrl: json['photoUrl'] as String?,
      hours: _hoursFromJson(json['hours']),
      instapay: (json['instapay'] as String?)?.trim().isEmpty ?? true
          ? null
          : (json['instapay'] as String).trim(),
      paymentPolicy: json['paymentPolicy'] == null
          ? null
          : enumByName(
              PaymentPolicy.values,
              json['paymentPolicy'],
              PaymentPolicy.none,
            ),
    );
  }

  static Map<String, DayHours>? _hoursFromJson(Object? json) {
    if (json is! Map) return null;
    return {
      for (final e in json.entries)
        // A day without both times is skipped (closed), never a crash.
        if (e.value is Map &&
            (e.value as Map)['open'] is String &&
            (e.value as Map)['close'] is String)
          e.key as String: DayHours.fromJson(
            Map<String, dynamic>.from(e.value as Map),
          ),
    };
  }

  /// The venue without its menu, for `venues/{id}`.
  Map<String, dynamic> toJson() => {
    'name': name,
    'area': area,
    'kind': kind.name,
    'needsPreorder': needsPreorder,
    'deposit': deposit.piastres,
    'paymentPolicy': paymentPolicy.name,
    'lat': ?lat,
    'lng': ?lng,
    'photoUrl': ?photoUrl,
    'instapay': ?instapay,
    if (hours != null)
      'hours': {for (final e in hours!.entries) e.key: e.value.toJson()},
  };

  /// Reads a menu stored at `menus/{venueId}`, in its saved order.
  static List<MenuItem> menuFromJson(Object? json) => [
    for (final entry in byPosition(json))
      MenuItem.fromJson(entry.key, entry.value),
  ];

  /// The menu for `menus/{id}`, keyed by dish id, keeping its order.
  Map<String, dynamic> menuToJson() => {
    for (final (i, item) in menu.indexed)
      item.id: {...item.toJson(), 'position': i},
  };

  /// The venue with its menu in one object, as outings keep their own copy.
  factory Venue.fromFullJson(String id, Map<String, dynamic> json) =>
      Venue.fromJson(id, json, menu: menuFromJson(json['menu']));

  Map<String, dynamic> toFullJson() => {...toJson(), 'menu': menuToJson()};

  Venue copyWith({
    bool? needsPreorder,
    Money? deposit,
    List<MenuItem>? menu,
    double? lat,
    double? lng,
    String? photoUrl,
    Map<String, DayHours>? hours,
    String? instapay,
    PaymentPolicy? paymentPolicy,
  }) {
    return Venue(
      id: id,
      name: name,
      area: area,
      kind: kind,
      needsPreorder: needsPreorder ?? this.needsPreorder,
      deposit: deposit ?? this.deposit,
      menu: menu ?? this.menu,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      photoUrl: photoUrl ?? this.photoUrl,
      hours: hours ?? this.hours,
      // An empty text clears it.
      instapay: instapay == null
          ? this.instapay
          : (instapay.trim().isEmpty ? null : instapay.trim()),
      paymentPolicy: paymentPolicy ?? _paymentPolicy,
    );
  }
}
