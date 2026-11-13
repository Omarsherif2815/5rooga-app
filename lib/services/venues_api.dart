import '../models/json.dart';
import '../models/models.dart';
import 'db_api.dart';

/// Reads venues and their menus (`venues/{id}` and `menus/{venueId}`), and
/// links a venue manager to their venue (`venueManagers/{venueId}`).
class VenuesApi {
  const VenuesApi(this._db);

  final DbApi _db;

  /// Every venue with its menu, sorted by name.
  Future<List<Venue>> fetchAll() async {
    final venues = jsonMap(await _db.get('venues'));
    final menus = jsonMap(await _db.get('menus'));
    final list = [
      for (final entry in venues.entries)
        Venue.fromJson(
          entry.key,
          jsonMap(entry.value),
          menu: Venue.menuFromJson(menus[entry.key]),
        ),
    ];
    list.sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  /// One venue with its menu, or null when `venues/{id}` doesn't exist.
  /// Used to show the database's copy again after a failed save.
  Future<Venue?> fetchVenue(String id) async {
    final json = await _db.get('venues/$id');
    if (json == null) return null;
    final menu = await _db.get('menus/$id');
    return Venue.fromJson(id, jsonMap(json), menu: Venue.menuFromJson(menu));
  }

  /// Saves the venue's settings (name, deposit, pre-order, location...)
  /// with a PATCH of `venues/{id}`. The menu is saved apart ([saveMenu]).
  Future<void> saveVenue(Venue venue) =>
      _db.patch('venues/${venue.id}', venue.toJson());

  /// Replaces the whole menu at `menus/{id}` (one PUT), each dish with its
  /// `position`, so removed dishes go and the order is kept. An empty menu
  /// removes the node.
  Future<void> saveMenu(Venue venue) =>
      _db.put('menus/${venue.id}', venue.menuToJson());

  /// The ids of the venues that already have a manager
  /// (`venueManagers/{venueId}: managerUid`).
  Future<Set<String>> fetchClaims() async =>
      jsonMap(await _db.get('venueManagers')).keys.toSet();

  /// Makes [uid] the manager of the listed venue [venueId], in one root
  /// PATCH. The rules refuse it when the venue already has a manager or the
  /// user already runs a venue (first come, first served).
  Future<void> claim(String uid, String venueId) =>
      _db.update(claimPaths(uid, venueId));

  /// Adds [venue] (not listed yet) and makes [uid] its manager, in one root
  /// PATCH. The venue starts without a menu.
  Future<void> createVenue(String uid, Venue venue) =>
      _db.update(createPaths(uid, venue));

  /// `{venueManagers/{venueId}: uid, users/{uid}/venueId: venueId}`.
  Map<String, Object?> claimPaths(String uid, String venueId) => {
    'venueManagers/$venueId': uid,
    'users/$uid/venueId': venueId,
  };

  /// [claimPaths] plus the new venue at `venues/{id}`.
  Map<String, Object?> createPaths(String uid, Venue venue) => {
    'venues/${venue.id}': venue.toJson(),
    ...claimPaths(uid, venue.id),
  };
}
