import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/logic/split.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/services/fake_data.dart';

/// Through real JSON text, as the database would send it back.
Map<String, dynamic> roundTrip(Map<String, dynamic> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

void main() {
  test('a venue and its menu survive JSON, in order', () {
    const venue = FakeData.cafeNile;
    final back = Venue.fromJson(
      venue.id,
      roundTrip(venue.toJson()),
      menu: Venue.menuFromJson(roundTrip(venue.menuToJson())),
    );
    expect(back.name, venue.name);
    expect(back.kind, venue.kind);
    expect(back.deposit, const Money.egp(200));
    expect(back.needsPreorder, isTrue);
    expect(
      [for (final m in back.menu) m.id],
      [for (final m in venue.menu) m.id],
    );
    final mezze = back.menuItem('mezze');
    expect(mezze.price, const Money.egp(240));
    expect(mezze.section, MenuSection.starters);
    expect(mezze.tags, {DishTag.vegetarian, DishTag.goodToShare});
    expect(back.menuItem('mango').available, isFalse);
  });

  test('venue location and photo survive JSON', () {
    const venue = Venue(
      id: 'cafe-nile',
      name: 'Café Nile',
      area: 'Zamalek',
      kind: VenueKind.restaurant,
      lat: 30.0609,
      lng: 31.2234,
      photoUrl: 'https://res.cloudinary.com/demo/image/upload/cover.jpg',
    );
    final back = Venue.fromJson(venue.id, roundTrip(venue.toJson()));
    expect(back.lat, 30.0609);
    expect(back.lng, 31.2234);
    expect(back.photoUrl, venue.photoUrl);

    // Whole-number coordinates come back from JSON as ints.
    final whole = Venue.fromJson('x', {'name': 'X', 'lat': 30, 'lng': 31});
    expect(whole.lat, 30.0);
    expect(whole.lng, 31.0);

    // A venue without a location writes no lat/lng keys.
    final json = FakeData.cafeNile.copyWith().toJson();
    expect(json['lat'], 30.0609);
    final none = Venue.fromJson('y', {'name': 'Y'});
    expect(none.lat, isNull);
    expect(none.toJson().containsKey('lat'), isFalse);
    expect(none.toJson().containsKey('photoUrl'), isFalse);
  });

  test('copyWith keeps the location (setDeposit must not drop it)', () {
    final changed = FakeData.cafeNile.copyWith(deposit: const Money.egp(300));
    expect(changed.deposit, const Money.egp(300));
    expect(changed.lat, 30.0609);
    expect(changed.lng, 31.2234);
    expect(changed.copyWith(needsPreorder: false).lat, 30.0609);
    final withPhoto = changed.copyWith(photoUrl: 'https://x.test/a.jpg');
    expect(withPhoto.copyWith(menu: const []).photoUrl, 'https://x.test/a.jpg');

    final venues = VenuesProvider()
      ..setDeposit('cafe-nile', const Money.egp(300))
      ..setNeedsPreorder('cafe-nile', false);
    final saved = venues.byId('cafe-nile');
    expect(saved.deposit, const Money.egp(300));
    expect(saved.toJson()['lat'], 30.0609);
    expect(saved.toJson()['lng'], 31.2234);
  });

  test('every fake venue has coordinates for the seed', () {
    for (final v in FakeData.venues) {
      expect(v.lat, isNotNull, reason: v.id);
      expect(v.lng, isNotNull, reason: v.id);
      expect(v.toJson().containsKey('lat'), isTrue, reason: v.id);
    }
  });

  test('a dish photo is written only when it is an https URL', () {
    const local = MenuItem(
      id: 'mezze',
      name: 'Mezze platter',
      price: Money.egp(240),
      photoPath: '/data/user/0/rooga/cache/image_picker123.jpg',
    );
    expect(local.toJson().containsKey('photoUrl'), isFalse);

    final uploaded = local.copyWith(
      photoPath: 'https://res.cloudinary.com/demo/image/upload/mezze.jpg',
    );
    expect(uploaded.toJson()['photoUrl'], uploaded.photoPath);
    final back = MenuItem.fromJson('mezze', roundTrip(uploaded.toJson()));
    expect(back.photoPath, uploaded.photoPath);

    expect(
      local.copyWith(clearPhoto: true).toJson().containsKey('photoUrl'),
      isFalse,
    );
  });

  test('price level comes from the average dish, or the deposit', () {
    expect(FakeData.sakiaRooftop.priceLevel, 1); // average 80 EGP
    expect(FakeData.cafeNile.priceLevel, 2); // average 194 EGP
    expect(FakeData.strikeAlley.priceLevel, 2); // no menu, deposit 150 EGP
    expect(FakeData.lockedRoom.priceLevel, 3); // no menu, deposit 250 EGP
    const free = Venue(id: 'f', name: 'F', area: 'A', kind: VenueKind.cafe);
    expect(free.priceLevel, 1);
  });

  test('money is stored as int piastres', () {
    expect(FakeData.cafeNile.toJson()['deposit'], 20000);
    expect(FakeData.cafeNile.menu.first.toJson()['price'], 24000);
  });

  test('missing values read as empty (the database drops empty maps)', () {
    final outing = Outing.fromJson('x', {
      'name': 'Lunch',
      'organizerId': 'sara',
    }, currentUserId: 'youssef');
    expect(outing.members, isEmpty);
    expect(outing.date, isNull);
    expect(outing.venue, isNull);
    expect(outing.votes, isEmpty);
    expect(outing.hasJoined, isFalse);
  });

  for (final outing in FakeData.outings) {
    test('outing "${outing.name}" survives JSON', () {
      final back = Outing.fromJson(
        outing.id,
        roundTrip(outing.toJson()),
        currentUserId: outing.currentUserId,
      );
      expect(back.toJson(), outing.toJson());
      expect(back.hasJoined, outing.hasJoined);
      expect(back.stage, outing.stage);
      expect(back.date, outing.date);
    });
  }

  test('the reference bill still splits the same after JSON', () {
    final outing = FakeData.fridayDinner;
    // From the database only those who joined are going (see goingIds);
    // in the fixture everyone has joined.
    final json = {
      ...outing.toJson(),
      'joined': {for (final m in outing.members) m.id: true},
    };
    final back = Outing.fromJson(
      outing.id,
      roundTrip(json),
      currentUserId: 'youssef',
    );
    final split = splitBill(back.bill);
    expect(split.leftToPay, const Money.egp(2333));
    expect(back.statusOf('sara'), PaymentStatus.cashPending);
    expect(back.exceptionReasons, {'omar': 'Birthday'});
  });

  test('app user and points entry survive JSON', () {
    const user = AppUser(
      id: 'u1',
      name: 'Youssef Adel',
      email: 'youssef@5rooga.test',
      role: UserRole.member,
      friendCode: 'K7P2QX',
    );
    final json = user.toJson();
    // Points live at loyalty/{uid}, not in the profile.
    expect(json.containsKey('points'), isFalse);
    final userBack = AppUser.fromJson('u1', roundTrip(json));
    expect(userBack.role, UserRole.member);
    expect(userBack.email, 'youssef@5rooga.test');
    expect(userBack.friendCode, 'K7P2QX');
    expect(userBack.firstName, 'Youssef');
    expect(userBack.photoUrl, isNull);

    final entry = PointsEntry(
      id: 'p1',
      points: -200,
      label: 'Friday dinner',
      at: DateTime(2026, 11, 12, 22),
      outingId: 'friday-dinner',
    );
    final entryBack = PointsEntry.fromJson('p1', roundTrip(entry.toJson()));
    expect(entryBack.points, -200);
    expect(entryBack.at, entry.at);
    expect(entryBack.isEarned, isFalse);
  });
}
