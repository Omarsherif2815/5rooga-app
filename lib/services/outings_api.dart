import '../models/json.dart';
import '../models/models.dart';
import 'db_api.dart';
import 'live_value.dart';

/// Outings in the database: `outings/{id}`, the members' index
/// `userOutings/{uid}`, and the venue managers (`venueManagers/{venueId}`).
///
/// Writes are path maps from `OutingWrites`, sent with [update]. The `watch`
/// methods are live streams (see [watchPath]); they end with `DbReadDenied`
/// when the rules stop allowing the read (e.g. removed from the outing).
///
/// Not final: provider tests use a subclass that returns their own streams.
class OutingsApi {
  /// [refreshToken] gets a new sign-in token when a live stream reports
  /// it expired. By default it is the database's own 401 handler
  /// (`DbApi.onUnauthorized`, set by the AuthProvider), which does the
  /// same. [backoff] and [live] are passed to [watchPath] (tests use zero
  /// backoff).
  OutingsApi(
    this._db, {
    this.refreshToken,
    this.backoff = defaultBackoff,
    this.live = useLiveStream,
  });

  final DbApi _db;
  final Future<void> Function({bool force})? refreshToken;
  final Duration Function(int failures) backoff;
  final bool live;

  /// Sends one multi-path write (a map from `OutingWrites`). Either every
  /// path is written or none.
  Future<void> update(Map<String, Object?> paths) => _db.update(paths);

  /// The outing [id] as seen by [currentUserId], or null when it doesn't
  /// exist.
  Future<Outing?> fetch(String id, {required String currentUserId}) async =>
      _outing(id, await _db.get('outings/$id'), currentUserId);

  /// The ids of the outings [uid] is in or invited to
  /// (`userOutings/{uid}`), now and after every change.
  Stream<Set<String>> watchIndex(String uid) =>
      _watch('userOutings/$uid').map(idSetFromJson);

  /// The outing [id] as seen by [currentUserId], now and after every change;
  /// null while it doesn't exist.
  Stream<Outing?> watchOuting(String id, {required String currentUserId}) =>
      _watch('outings/$id').map((json) => _outing(id, json, currentUserId));

  /// Every outing at [venueId], for its manager [managerUid]: the query
  /// `outings?orderBy="venueId"&equalTo="{venueId}"`, which the rules allow
  /// only for that venue's manager. Soonest first, undated last.
  Stream<List<Outing>> watchBookings(
    String venueId, {
    required String managerUid,
  }) => _watch(
    'outings',
    query: {'orderBy': 'venueId', 'equalTo': venueId},
  ).map((json) => _bookings(json, managerUid));

  /// Whether [venueId] has a manager on 5rooga
  /// (`venueManagers/{venueId}` exists). Without one the organizer acts as
  /// the venue (see `afterPlanning`).
  Future<bool> hasManager(String venueId) async =>
      await _db.get('venueManagers/$venueId') != null;

  Stream<Object?> _watch(String path, {Map<String, String> query = const {}}) =>
      watchPath(
        _db,
        path,
        query: query,
        refreshToken: _refresh,
        backoff: backoff,
        live: live,
      );

  Future<void> _refresh({bool force = false}) async {
    final refresh = refreshToken;
    if (refresh != null) return refresh(force: force);
    await _db.onUnauthorized?.call();
  }

  static Outing? _outing(String id, Object? json, String currentUserId) {
    if (json is! Map) return null;
    return Outing.fromJson(id, jsonMap(json), currentUserId: currentUserId);
  }

  static List<Outing> _bookings(Object? json, String managerUid) {
    final list = [
      for (final entry in jsonMap(json).entries)
        ?_outing(entry.key, entry.value, managerUid),
    ];
    list.sort((a, b) {
      final da = a.date, db = b.date;
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return da.compareTo(db);
    });
    return list;
  }
}
