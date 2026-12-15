import '../logic/hours.dart';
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

  /// Everyone's mobile number, which the venue sees on a booking
  /// (change #31). Youssef's is also on his demo profile.
  static const phones = {
    'youssef': '01012345678',
    'sara': '01123456789',
    'ali': '01234567890',
    'omar': '01598765432',
    'mariam': '01055501234',
  };

  /// Where the dish photos are (Pexels stock photos, uploaded to our
  /// Cloudinary; the originals are in seed/dish_photos/).
  static const _dishPhotos = 'https://res.cloudinary.com/p2yklhdq/image/upload';

  static const cafeNile = Venue(
    id: 'cafe-nile',
    hours: _restaurantHours,
    name: 'Café Nile',
    area: 'Zamalek',
    lat: 30.0609,
    lng: 31.2234,
    kind: VenueKind.restaurant,
    needsPreorder: true,
    deposit: Money.egp(200),
    instapay: 'cafenile@instapay',
    menu: [
      MenuItem(
        id: 'mezze',
        name: 'Mezze platter',
        price: Money.egp(240),
        photoPath:
            '$_dishPhotos/v1797277741/rooga/dishes/p67oekbclbw6iu3w4ffk.jpg',
        section: MenuSection.starters,
        description: 'Hummus, baba ghanoush, falafel and warm bread.',
        tags: {DishTag.vegetarian, DishTag.goodToShare},
      ),
      MenuItem(
        id: 'grill',
        name: 'Mixed grill',
        price: Money.egp(285),
        photoPath:
            '$_dishPhotos/v1797277729/rooga/dishes/r4umblgqdrgy6t8kxzqf.jpg',
        description: 'Kofta, shish tawook and lamb chops with rice and salad.',
        tags: {DishTag.spicy},
      ),
      MenuItem(
        id: 'ribeye',
        name: 'Ribeye steak',
        price: Money.egp(465),
        photoPath:
            '$_dishPhotos/v1797277746/rooga/dishes/duunobwuipyjs6txrt4h.jpg',
        description: 'With pepper sauce and grilled vegetables.',
      ),
      MenuItem(
        id: 'pasta',
        name: 'Seafood pasta',
        price: Money.egp(312),
        photoPath:
            '$_dishPhotos/v1797277743/rooga/dishes/ekn9wsmclppgba246g2z.jpg',
        description: 'Shrimp and calamari in a light tomato sauce.',
      ),
      MenuItem(
        id: 'shawarma',
        name: 'Chicken shawarma plate',
        price: Money.egp(236),
        photoPath:
            '$_dishPhotos/v1797277750/rooga/dishes/wh0xkjopn5vxlbycj0th.jpg',
        description: 'With garlic sauce, pickles and fries.',
      ),
      MenuItem(
        id: 'fries',
        name: 'Fries',
        price: Money.egp(62),
        photoPath:
            '$_dishPhotos/v1797277726/rooga/dishes/hntjtbeqrgcseh34igyf.jpg',
        section: MenuSection.starters,
        tags: {DishTag.vegetarian, DishTag.goodToShare},
      ),
      MenuItem(
        id: 'cake',
        name: 'Molten cake',
        price: Money.egp(120),
        photoPath:
            '$_dishPhotos/v1797277720/rooga/dishes/kz5nqzgaknd9uc99jvol.jpg',
        section: MenuSection.desserts,
        description: 'Warm chocolate cake with vanilla ice cream.',
        tags: {DishTag.vegetarian},
      ),
      MenuItem(
        id: 'kunafa',
        name: 'Kunafa',
        price: Money.egp(140),
        photoPath:
            '$_dishPhotos/v1797277731/rooga/dishes/ruvbmenyaedtystqaheo.jpg',
        section: MenuSection.desserts,
        description: 'With cream and pistachio.',
        tags: {DishTag.vegetarian, DishTag.goodToShare},
      ),
      MenuItem(
        id: 'lemon',
        name: 'Lemon mint',
        price: Money.egp(95),
        photoPath:
            '$_dishPhotos/v1797277736/rooga/dishes/ckuapgyg1vn3v30mehmy.jpg',
        section: MenuSection.drinks,
      ),
      MenuItem(
        id: 'latte',
        name: 'Iced latte',
        price: Money.egp(75),
        photoPath:
            '$_dishPhotos/v1797277734/rooga/dishes/zgxl7gcfobagyrjggulz.jpg',
        section: MenuSection.drinks,
      ),
      MenuItem(
        id: 'mango',
        name: 'Mango juice',
        price: Money.egp(110),
        photoPath:
            '$_dishPhotos/v1797277738/rooga/dishes/wcni9645m2fvgocntnoq.jpg',
        section: MenuSection.drinks,
        available: false,
      ),
    ],
  );

  static const sakiaRooftop = Venue(
    id: 'sakia-rooftop',
    hours: _cafeHours,
    name: 'Sakia Rooftop',
    area: 'Garden City',
    lat: 30.0366,
    lng: 31.2317,
    kind: VenueKind.cafe,
    // Everyone orders ahead and pays their whole share before the booking
    // (change #28).
    needsPreorder: true,
    paymentPolicy: PaymentPolicy.full,
    menu: [
      MenuItem(
        id: 'tea',
        name: 'Mint tea',
        price: Money.egp(45),
        photoPath:
            '$_dishPhotos/v1797277758/rooga/dishes/d77b9sijtkdmpjxe4dnj.jpg',
        section: MenuSection.drinks,
      ),
      MenuItem(
        id: 'coffee',
        name: 'Turkish coffee',
        price: Money.egp(55),
        photoPath:
            '$_dishPhotos/v1797277722/rooga/dishes/fytj8xiu0kkhjl7cyhml.jpg',
        section: MenuSection.drinks,
      ),
      MenuItem(
        id: 'sahlab',
        name: 'Sahlab',
        price: Money.egp(70),
        photoPath:
            '$_dishPhotos/v1797277747/rooga/dishes/tnozuhupbtcpqnuprlm0.jpg',
        section: MenuSection.drinks,
        description: 'Hot milk pudding drink with nuts and cinnamon.',
      ),
      MenuItem(
        id: 'feteer',
        name: 'Sweet feteer',
        price: Money.egp(150),
        photoPath:
            '$_dishPhotos/v1797277724/rooga/dishes/lrq73d9hqzlbcx0kllxq.jpg',
        section: MenuSection.desserts,
        description: 'Layered pastry with honey and cream.',
        tags: {DishTag.vegetarian, DishTag.goodToShare},
      ),
    ],
  );

  static const strikeAlley = Venue(
    id: 'strike-alley',
    hours: _bowlingHours,
    name: 'Strike Alley Maadi',
    area: 'Maadi',
    lat: 29.9602,
    lng: 31.2569,
    kind: VenueKind.bowling,
    deposit: Money.egp(150),
  );

  static const smashPadel = Venue(
    id: 'smash-padel',
    hours: _padelHours,
    name: 'Zamalek Smash Padel',
    area: 'Zamalek',
    lat: 30.0665,
    lng: 31.2160,
    kind: VenueKind.padel,
    deposit: Money.egp(100),
  );

  static const lockedRoom = Venue(
    id: 'locked-room',
    hours: _escapeRoomHours,
    name: 'The Locked Room',
    area: 'Heliopolis',
    lat: 30.0911,
    lng: 31.3225,
    kind: VenueKind.escapeRoom,
    deposit: Money.egp(250),
  );

  static const puzzleBox = Venue(
    id: 'puzzle-box',
    hours: _escapeRoomHours,
    name: 'Puzzle Box',
    area: 'New Cairo',
    lat: 30.0074,
    lng: 31.4913,
    kind: VenueKind.escapeRoom,
    deposit: Money.egp(200),
  );

  // Working hours (the same every day): cafés 9 AM – 1 AM, restaurants
  // 12 PM – 1 AM, bowling 12 PM – 2 AM, padel 7 AM – 12 AM, escape rooms
  // 12 PM – 12 AM.
  static const _cafeHours = {
    'mon': DayHours('09:00', '01:00'),
    'tue': DayHours('09:00', '01:00'),
    'wed': DayHours('09:00', '01:00'),
    'thu': DayHours('09:00', '01:00'),
    'fri': DayHours('09:00', '01:00'),
    'sat': DayHours('09:00', '01:00'),
    'sun': DayHours('09:00', '01:00'),
  };
  static const _restaurantHours = {
    'mon': DayHours('12:00', '01:00'),
    'tue': DayHours('12:00', '01:00'),
    'wed': DayHours('12:00', '01:00'),
    'thu': DayHours('12:00', '01:00'),
    'fri': DayHours('12:00', '01:00'),
    'sat': DayHours('12:00', '01:00'),
    'sun': DayHours('12:00', '01:00'),
  };
  static const _bowlingHours = {
    'mon': DayHours('12:00', '02:00'),
    'tue': DayHours('12:00', '02:00'),
    'wed': DayHours('12:00', '02:00'),
    'thu': DayHours('12:00', '02:00'),
    'fri': DayHours('12:00', '02:00'),
    'sat': DayHours('12:00', '02:00'),
    'sun': DayHours('12:00', '02:00'),
  };
  static const _padelHours = {
    'mon': DayHours('07:00', '00:00'),
    'tue': DayHours('07:00', '00:00'),
    'wed': DayHours('07:00', '00:00'),
    'thu': DayHours('07:00', '00:00'),
    'fri': DayHours('07:00', '00:00'),
    'sat': DayHours('07:00', '00:00'),
    'sun': DayHours('07:00', '00:00'),
  };
  static const _escapeRoomHours = {
    'mon': DayHours('12:00', '00:00'),
    'tue': DayHours('12:00', '00:00'),
    'wed': DayHours('12:00', '00:00'),
    'thu': DayHours('12:00', '00:00'),
    'fri': DayHours('12:00', '00:00'),
    'sat': DayHours('12:00', '00:00'),
    'sun': DayHours('12:00', '00:00'),
  };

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
    status: OutingStatus.deposits,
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
    // Everyone accepted to share Sara's mezze.
    shareReplies: const {
      'youssef': {'sara~mezze': true},
      'omar': {'sara~mezze': true},
      'ali': {'sara~mezze': true},
    },
    ordersConfirmed: const {'youssef', 'sara', 'omar', 'ali'},
    depositsPaid: const {'sara', 'ali'},
    // Omar sent his by InstaPay; Café Nile (the demo manager) still has to
    // confirm it.
    depositsPending: const {'omar'},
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
    status: OutingStatus.confirmed,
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
    status: OutingStatus.vote,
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
  /// Strike Alley has accepted the booking, so the deposits are open.
  static final bowlingNight = Outing(
    id: 'bowling-night',
    name: 'Bowling night',
    date: DateTime(2026, 11, 14, 18),
    organizerId: mariam.id,
    status: OutingStatus.deposits,
    members: const [youssef, mariam, sara, omar],
    currentUserId: youssef.id,
    candidates: const [strikeAlley],
    venue: strikeAlley,
    hasJoined: false,
    depositsPaid: const {'mariam'},
    // Sara sent hers by InstaPay; Strike Alley still has to confirm it.
    depositsPending: const {'sara'},
  );

  static final outings = [fridayDinner, padelDoubles, escapeRoom, bowlingNight];

  /// The demo user's points history, newest first. Earlier outings (not
  /// the ones above); together they make the demo balance of 240.
  static final pointsHistory = [
    PointsEntry(
      id: 'h3',
      points: -200,
      label: 'Movie night',
      at: DateTime(2026, 10, 24, 22),
    ),
    PointsEntry(
      id: 'h2',
      points: 264,
      label: 'Padel tournament',
      at: DateTime(2026, 10, 10, 21),
    ),
    PointsEntry(
      id: 'h1',
      points: 176,
      label: 'Brunch by the Nile',
      at: DateTime(2026, 9, 20, 13),
    ),
  ];
}
