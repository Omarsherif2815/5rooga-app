import '../models/json.dart';
import '../models/models.dart';
import 'db_api.dart';

/// Reads venues and their menus (`venues/{id}` and `menus/{venueId}`), and
/// saves a manager's changes to their own venue. The admin links managers
/// to venues (`venueManagers/{venueId}`) in the Firebase console.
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
  /// (`instapay: null` removes an InstaPay address the manager cleared.)
  Future<void> saveVenue(Venue venue) => _db.patch('venues/${venue.id}', {
    ...venue.toJson(),
    'instapay': venue.instapay,
  });

  /// Replaces the whole menu at `menus/{id}` (one PUT), each dish with its
  /// `position`, so removed dishes go and the order is kept. An empty menu
  /// removes the node.
  Future<void> saveMenu(Venue venue) =>
      _db.put('menus/${venue.id}', venue.menuToJson());
}
