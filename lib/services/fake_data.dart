import '../logic/money.dart';
import '../models/models.dart';

/// Fake data until the Firebase backend is ready. All venue names are
/// invented.
abstract final class FakeData {
  static const youssef = Member(id: 'youssef', name: 'Youssef', colorIndex: 0);
  static const sara = Member(id: 'sara', name: 'Sara', colorIndex: 1);
  static const ali = Member(id: 'ali', name: 'Ali', colorIndex: 2);
  // The 4th and 5th members repeat person colours 1 and 2.
  static const omar = Member(id: 'omar', name: 'Omar', colorIndex: 3);
  static const mariam = Member(id: 'mariam', name: 'Mariam', colorIndex: 4);

  /// The current user's friends, who can be invited to an outing.
  static const friends = [sara, omar, ali, mariam];

  static const cafeNile = Venue(
    id: 'cafe-nile',
    name: 'Café Nile',
    area: 'Zamalek',
    kind: VenueKind.restaurant,
    needsPreorder: true,
    deposit: Money.egp(200),
    menu: [
      MenuItem(
        id: 'mezze',
        name: 'Mezze platter',
        price: Money.egp(240),
        section: MenuSection.starters,
        description: 'Hummus, baba ghanoush, falafel and warm bread.',
        tags: {DishTag.vegetarian, DishTag.goodToShare},
      ),
      MenuItem(
        id: 'grill',
        name: 'Mixed grill',
        price: Money.egp(285),
        description: 'Kofta, shish tawook and lamb chops with rice and salad.',
        tags: {DishTag.spicy},
      ),
      MenuItem(
        id: 'ribeye',
        name: 'Ribeye steak',
        price: Money.egp(465),
        description: 'With pepper sauce and grilled vegetables.',
      ),
      MenuItem(
        id: 'pasta',
        name: 'Seafood pasta',
        price: Money.egp(312),
        description: 'Shrimp and calamari in a light tomato sauce.',
      ),
      MenuItem(
        id: 'shawarma',
        name: 'Chicken shawarma plate',
        price: Money.egp(236),
        description: 'With garlic sauce, pickles and fries.',
      ),
      MenuItem(
        id: 'fries',
        name: 'Fries',
        price: Money.egp(62),
        section: MenuSection.starters,
        tags: {DishTag.vegetarian, DishTag.goodToShare},
      ),
      MenuItem(
        id: 'cake',
        name: 'Molten cake',
        price: Money.egp(120),
        section: MenuSection.desserts,
        description: 'Warm chocolate cake with vanilla ice cream.',
        tags: {DishTag.vegetarian},
      ),
      MenuItem(
        id: 'kunafa',
        name: 'Kunafa',
        price: Money.egp(140),
        section: MenuSection.desserts,
        description: 'With cream and pistachio.',
        tags: {DishTag.vegetarian, DishTag.goodToShare},
      ),
      MenuItem(
        id: 'lemon',
        name: 'Lemon mint',
        price: Money.egp(95),
        section: MenuSection.drinks,
      ),
      MenuItem(
        id: 'latte',
        name: 'Iced latte',
        price: Money.egp(75),
        section: MenuSection.drinks,
      ),
      MenuItem(
        id: 'mango',
        name: 'Mango juice',
        price: Money.egp(110),
        section: MenuSection.drinks,
        available: false,
      ),
    ],
  );

  static const sakiaRooftop = Venue(
    id: 'sakia-rooftop',
    name: 'Sakia Rooftop',
    area: 'Garden City',
    kind: VenueKind.cafe,
    menu: [
      MenuItem(
        id: 'tea',
        name: 'Mint tea',
        price: Money.egp(45),
        section: MenuSection.drinks,
      ),
      MenuItem(
        id: 'coffee',
        name: 'Turkish coffee',
        price: Money.egp(55),
        section: MenuSection.drinks,
      ),
      MenuItem(
        id: 'sahlab',
        name: 'Sahlab',
        price: Money.egp(70),
        section: MenuSection.drinks,
        description: 'Hot milk pudding drink with nuts and cinnamon.',
      ),
      MenuItem(
        id: 'feteer',
        name: 'Sweet feteer',
        price: Money.egp(150),
        section: MenuSection.desserts,
        description: 'Layered pastry with honey and cream.',
        tags: {DishTag.vegetarian, DishTag.goodToShare},
      ),
    ],
  );

  static const strikeAlley = Venue(
    id: 'strike-alley',
    name: 'Strike Alley Maadi',
    area: 'Maadi',
    kind: VenueKind.bowling,
    deposit: Money.egp(150),
  );

  static const smashPadel = Venue(
    id: 'smash-padel',
    name: 'Zamalek Smash Padel',
    area: 'Zamalek',
    kind: VenueKind.padel,
    deposit: Money.egp(100),
  );

  static const lockedRoom = Venue(
    id: 'locked-room',
    name: 'The Locked Room',
    area: 'Heliopolis',
    kind: VenueKind.escapeRoom,
    deposit: Money.egp(250),
  );

  static const puzzleBox = Venue(
    id: 'puzzle-box',
    name: 'Puzzle Box',
    area: 'New Cairo',
    kind: VenueKind.escapeRoom,
    deposit: Money.egp(200),
  );

  /// Every place the app knows about, for the "New outing" form.
  static const venues = [
    cafeNile,
    sakiaRooftop,
    strikeAlley,
    smashPadel,
    lockedRoom,
    puzzleBox,
  ];

  /// Friday dinner at Café Nile. Its bill matches the reference bill in
  /// CLAUDE.md: left to pay 2,333 EGP; You 780, Sara 645, Omar 0, Ali 908.
  static final fridayDinner = Outing(
    id: 'friday-dinner',
    name: 'Friday dinner',
    date: DateTime(2026, 11, 12, 20),
    tableLabel: 'table 7',
    organizerId: sara.id,
    stage: OutingStage.deposits,
    isLive: true,
    members: const [youssef, sara, omar, ali],
    currentUserId: youssef.id,
    candidates: const [cafeNile],
    venue: cafeNile,
    orders: const {
      'youssef': {'grill': 1, 'lemon': 1},
      'sara': {'shawarma': 1, 'cake': 1, 'latte': 1},
      'omar': {'pasta': 1, 'kunafa': 1},
      'ali': {'ribeye': 1, 'fries': 1, 'mango': 1},
    },
    sharedOrders: const {
      'sara': {'mezze': 1},
    },
    ordersConfirmed: const {'youssef', 'sara', 'omar', 'ali'},
    depositsPaid: const {'sara', 'ali'},
    paymentStatuses: const {
      'youssef': PaymentStatus.notPaid,
      'sara': PaymentStatus.cashPending,
      'ali': PaymentStatus.paidOnline,
    },
    exceptionReasons: const {'omar': 'Birthday'},
    exceptionsNote: "Omar's birthday, he pays 0",
  );

  /// Padel doubles: already booked.
  static final padelDoubles = Outing(
    id: 'padel-doubles',
    name: 'Padel doubles',
    date: DateTime(2026, 11, 15, 21),
    organizerId: youssef.id,
    stage: OutingStage.booked,
    members: const [youssef, ali, omar, mariam],
    currentUserId: youssef.id,
    candidates: const [smashPadel],
    venue: smashPadel,
    depositsPaid: const {'youssef', 'ali', 'omar', 'mariam'},
  );

  /// Escape room: Ali is still collecting votes, and the date is open.
  static const escapeRoom = Outing(
    id: 'escape-room',
    name: 'Escape room',
    date: null,
    organizerId: 'ali',
    stage: OutingStage.vote,
    members: [youssef, ali, sara, mariam],
    currentUserId: 'youssef',
    candidates: [lockedRoom, puzzleBox],
    votes: {
      'ali': 'locked-room',
      'sara': 'puzzle-box',
      'mariam': 'locked-room',
    },
  );

  /// Bowling night: an invite from Mariam the user hasn't accepted yet.
  static final bowlingNight = Outing(
    id: 'bowling-night',
    name: 'Bowling night',
    date: DateTime(2026, 11, 14, 18),
    organizerId: mariam.id,
    stage: OutingStage.deposits,
    members: const [youssef, mariam, sara, omar],
    currentUserId: youssef.id,
    candidates: const [strikeAlley],
    venue: strikeAlley,
    hasJoined: false,
    depositsPaid: const {'mariam'},
  );

  static final outings = [fridayDinner, padelDoubles, escapeRoom, bowlingNight];
}
