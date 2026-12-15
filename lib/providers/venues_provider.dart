import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';

import '../logic/hours.dart';
import '../logic/money.dart';
import '../services/cloudinary_api.dart';
import '../services/fake_data.dart';
import '../services/local_cache.dart';
import '../services/location_service.dart';
import '../services/push_id.dart';
import '../services/venues_api.dart';
import '../models/models.dart';
import 'last_error.dart';

/// The venue the demo venue manager runs. A signed-in manager runs the one
/// in their profile (`user.venueId`); this is only the demo default.
const managedVenueId = 'cafe-nile';

/// Every place in the app, as their managers last set them up.
///
/// Outings keep their own copy of a venue from when they were planned, so
/// changing a price here does not change orders already placed.
///
/// Without a [VenuesApi] (demo mode and widget tests) it holds the fake
/// venues. With one it starts empty and shows only what the database has:
/// fake venues in a live build could be booked, and the rules
/// would refuse them.
///
/// A manager's changes show at once. With a [VenuesApi] they are also saved
/// in the background, one after the other: settings with a PATCH of
/// `venues/{id}`, the menu with a PUT of `menus/{id}`. If a save fails, the
/// venue is read again from the database and [lastError] says so.
///
/// Dish photos: a dish picked with a photo on the phone first shows that
/// local file. Before the menu is saved, the photo is uploaded to Cloudinary
/// ([CloudinaryApi]) and its `https://` address replaces the local path. If
/// the upload fails (or Cloudinary isn't set up), the dish is saved without
/// its photo and [lastError] says so. In demo mode the local path stays.
///
/// Offline: with a [LocalCache], [load] first shows the venues kept from the
/// last successful load, then fetches. A successful fetch replaces them and
/// is kept for next time; a failed one leaves them on screen and
/// [loadError] says when they were saved. Each successful save updates the
/// kept copy too.
///
/// Editing: a manager can only change a venue once the venues are the
/// database's ([canEdit]). Each menu save replaces the whole menu, so
/// editing an old copy from the cache could delete newer dishes. A load
/// that finishes while a venue has unsaved (or just saved) changes keeps
/// the copy on screen for that venue, so it can't undo them.
///
/// Near me: with a [LocationService], [locate] asks where the phone is.
/// Then [distanceKm] gives each venue's distance and [listed] puts the
/// nearest first (until [sortByName]). Without a position the order stays
/// as in [venues] (A-Z from the database).
class VenuesProvider extends ChangeNotifier with LastError {
  VenuesProvider([
    List<Venue>? initial,
    this._api,
    this._cloudinary,
    this._cache,
    this._location,
  ]) : _initial = initial ?? (_api == null ? FakeData.venues : const []),
       _venues = initial ?? (_api == null ? FakeData.venues : const []),
       // Given venues with a database (only tests do this) count as the
       // database's copy, so they can be edited without a load.
       _loaded = initial != null;

  /// What is shown before the first load and again after sign-out.
  final List<Venue> _initial;
  List<Venue> _venues;
  final VenuesApi? _api;
  final CloudinaryApi? _cloudinary;
  final LocalCache? _cache;
  final LocationService? _location;
  var _loading = false;
  bool _loaded;
  String? _loadError;
  String? _uid;
  var _disposed = false;

  /// When the venues shown were read from the database (now, or kept in
  /// the cache from earlier). Null until then.
  DateTime? _savedAt;

  /// Where the phone was when [locate] last worked, or null.
  LatLng? _here;
  var _nearMeFirst = false;
  var _locating = false;

  /// The [load] still running, so a second call (pull to refresh, Retry)
  /// waits for it instead of starting another fetch.
  Future<void>? _running;
  String? _runningUid;

  /// Goes up with every load and on sign-out. A load whose number is no
  /// longer the latest drops its result.
  var _loadSeq = 0;

  /// Counts the manager's edits. [_lastEdit] has, per venue, the count at
  /// its latest edit; [_pendingSaves] how many of its saves are queued.
  var _editCount = 0;
  final _lastEdit = <String, int>{};
  final _pendingSaves = <String, int>{};

  List<Venue> get venues => _venues;
  bool get loading => _loading;

  /// True once [venues] are the database's (always true without one).
  bool get loaded => _api == null || _loaded;

  /// Whether a manager can change venues now: only once they are the
  /// database's copy, not one kept on the phone from an earlier load.
  bool get canEdit => loaded;

  /// Why the last [load] failed, or null.
  String? get loadError => _loadError;

  /// Whether managers can add dish photos: always in demo mode (the photo
  /// stays on the phone), and in live mode only when Cloudinary is set up.
  bool get canAddPhotos => _api == null || _cloudinary != null;

  // Near me.

  /// Whether "Near me" can be offered (there is a [LocationService]).
  bool get canLocate => _location != null;

  /// True while [locate] waits for the position.
  bool get locating => _locating;

  /// True while [listed] puts the nearest venues first.
  bool get nearMeFirst => _nearMeFirst && _here != null;

  /// Asks where the phone is (the permission prompt shows the first time).
  /// On success the nearest venues come first in [listed]. Returns false
  /// when location is off or denied: the order stays as it was.
  Future<bool> locate() async {
    final location = _location;
    if (location == null || _disposed || _locating) return nearMeFirst;
    _locating = true;
    notifyListeners();
    LatLng? here;
    try {
      here = await location.here();
    } finally {
      if (!_disposed) {
        _locating = false;
        if (here != null) {
          _here = here;
          _nearMeFirst = true;
        }
        notifyListeners();
      }
    }
    return here != null;
  }

  /// Back to the usual order. The position is kept, so distances still
  /// show.
  void sortByName() {
    if (!_nearMeFirst) return;
    _nearMeFirst = false;
    notifyListeners();
  }

  /// Sets the position as if [locate] had found it.
  @visibleForTesting
  void setHere(double lat, double lng) {
    _here = (lat: lat, lng: lng);
    _nearMeFirst = true;
    notifyListeners();
  }

  /// How far [venue] is from the phone, in km, or null when the position or
  /// the venue's coordinates are unknown.
  double? distanceKm(Venue venue) {
    final here = _here;
    final lat = venue.lat;
    final lng = venue.lng;
    if (here == null || lat == null || lng == null) return null;
    return Geolocator.distanceBetween(here.lat, here.lng, lat, lng) / 1000;
  }

  /// The venues in the order Explore lists them: nearest first while
  /// [nearMeFirst] is on (venues without coordinates last, A-Z), otherwise
  /// as in [venues].
  List<Venue> get listed {
    if (!nearMeFirst) return _venues;
    final km = {for (final v in _venues) v.id: distanceKm(v)};
    return [..._venues]..sort((a, b) {
      final da = km[a.id];
      final db = km[b.id];
      if (da != null && db != null && da != db) return da.compareTo(db);
      if (da == null && db != null) return 1;
      if (da != null && db == null) return -1;
      return a.name.compareTo(b.name);
    });
  }

  /// Replaces the venues with the ones in the database (an empty database
  /// means no venues). Without a database (no `DATABASE_URL` in `.env`) the
  /// fake venues stay.
  ///
  /// Cached first: the first load after sign-in shows the cached venues at
  /// once (if any), then fetches. A successful fetch is saved to the cache.
  /// On an error the venues shown so far stay and [loadError] says why
  /// ("Offline. Showing places saved 12:40" when they came from the
  /// database earlier).
  ///
  /// Called again while a load is running (for the same user), it returns
  /// that load instead of starting a second one.
  Future<void> load() {
    if (_api == null || _disposed) return Future.value();
    final running = _running;
    if (running != null && _runningUid == _uid) return running;
    _runningUid = _uid;
    return _running = _load(++_loadSeq);
  }

  Future<void> _load(int seq) async {
    final api = _api!;
    // Signed out (or someone else signed in) meanwhile: drop the result.
    bool current() => !_disposed && seq == _loadSeq;
    final editsAtStart = _editCount;
    _showCached();
    _loading = true;
    _loadError = null;
    notifyListeners();
    var fetchedOk = false;
    try {
      final fetched = await api.fetchAll();
      if (!current()) return;
      _venues = _keepEdits(fetched, editsAtStart);
      _loaded = true;
      _savedAt = DateTime.now();
      fetchedOk = true;
    } catch (e) {
      // An Error too (e.g. a value of the wrong type in the database makes
      // fromJson throw a TypeError): otherwise the pages would keep showing
      // "Loading" with no Retry.
      if (!current()) return;
      if (e is! Exception) debugPrint('Could not read the venues: $e');
      final savedAt = _savedAt;
      _loadError = _cache != null && savedAt != null
          ? 'Offline. Showing places saved ${_savedLabel(savedAt)}'
          : e is Exception
          ? '$e'
          : "Couldn't read the places. Try again later.";
    } finally {
      if (current()) {
        _running = null;
        _loading = false;
        notifyListeners();
      }
    }
    if (fetchedOk) await _saveToCache();
  }

  /// [fetched], but with the copy on screen for each venue the manager
  /// changed since the load started or whose saves are still queued: the
  /// fetch may have read the database before those saves landed.
  List<Venue> _keepEdits(List<Venue> fetched, int editsAtStart) {
    final shown = {for (final v in _venues) v.id: v};
    bool changed(String id) =>
        (_pendingSaves[id] ?? 0) > 0 || (_lastEdit[id] ?? 0) > editsAtStart;
    return [
      for (final v in fetched)
        if (shown[v.id] != null && changed(v.id)) shown[v.id]! else v,
    ];
  }

  /// Loads again when the venues shown are older than [maxAge] (or were
  /// never loaded), e.g. when the app comes back to the screen. Does
  /// nothing without a database, while signed out, or while loading.
  Future<void> refreshIfStale({
    Duration maxAge = const Duration(minutes: 10),
  }) async {
    if (_api == null || _uid == null || _loading || _disposed) return;
    final savedAt = _savedAt;
    if (_loaded &&
        savedAt != null &&
        DateTime.now().difference(savedAt) < maxAge) {
      return;
    }
    await load();
  }

  /// Before the first fetch of a session: shows the cached venues, if any.
  void _showCached() {
    final cache = _cache;
    if (cache == null || _loaded || _savedAt != null) return;
    final cached = cache.loadVenues();
    if (cached == null) return;
    _venues = cached.venues;
    _savedAt = cached.savedAt;
  }

  /// Keeps the venues on screen for next time, once they are the
  /// database's (after a load, and after each successful save).
  Future<void> _saveToCache() async {
    final cache = _cache;
    final savedAt = _savedAt;
    if (cache == null || _disposed || !_loaded || savedAt == null) return;
    try {
      await cache.saveVenues(_venues, now: savedAt);
    } catch (e) {
      // Only the offline copy is lost; the venues on screen are fine.
      debugPrint('Could not cache the venues: $e');
    }
  }

  /// "12:40 PM" today, "3 Nov, 12:40 PM" on an earlier day.
  static String _savedLabel(DateTime savedAt) {
    final now = DateTime.now();
    final today =
        savedAt.year == now.year &&
        savedAt.month == now.month &&
        savedAt.day == now.day;
    return DateFormat(today ? 'h:mm a' : 'd MMM, h:mm a').format(savedAt);
  }

  /// Called by the provider tree whenever the `AuthProvider` changes.
  ///
  /// With phase-1 rules, reading venues needs a signed-in user, so the venues
  /// load after a session starts, and go back to the starting list after
  /// sign-out. The same user again (e.g. a new token) changes nothing.
  ///
  /// This runs while widgets build, so it never notifies right away: the
  /// load or clear runs in a microtask, after the build.
  void useSession(Session? session) {
    final uid = session?.uid;
    if (uid == _uid) return;
    _uid = uid;
    Future.microtask(uid == null ? _clear : load);
  }

  void _clear() {
    if (_disposed || _api == null) return;
    _loadSeq++;
    _running = null;
    _lastEdit.clear();
    _venues = _initial;
    _loading = false;
    _loaded = false;
    _loadError = null;
    _savedAt = null;
    _here = null;
    _nearMeFirst = false;
    clearLastError();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  List<Venue> get _state => _venues;
  set _state(List<Venue> value) {
    _venues = value;
    notifyListeners();
  }

  /// One venue by id.
  Venue byId(String id) => _venues.firstWhere((v) => v.id == id);

  /// One venue by id, or null if it doesn't exist.
  Venue? tryById(String id) => _venues.where((v) => v.id == id).firstOrNull;

  void _update(String venueId, Venue Function(Venue) change) {
    _state = [
      for (final v in _state)
        if (v.id == venueId) change(v) else v,
    ];
  }

  /// A manager's change: shown at once, unless [canEdit] is false (then
  /// nothing changes and it returns false).
  bool _edit(String venueId, Venue Function(Venue) change) {
    if (!canEdit) return false;
    _lastEdit[venueId] = ++_editCount;
    _update(venueId, change);
    return true;
  }

  // Saving in the background (live mode only).

  /// The saves still running, one after the other. Tests await it.
  Future<void> _writes = Future.value();

  @visibleForTesting
  Future<void> get pendingWrites => _writes;

  /// Saves the venue's settings once the saves before it are done.
  void _saveVenue(String venueId) =>
      _save(venueId, 'the venue settings', (api, v) => api.saveVenue(v));

  /// Saves the venue's whole menu once the saves before it are done.
  /// Dish photos still on the phone are uploaded first.
  void _saveMenu(String venueId) {
    final uid = _uid;
    _save(venueId, 'the menu', (api, venue) async {
      final photos = await _uploadPhotos(venue, uid);
      if (_disposed || uid != _uid) return;
      final now = tryById(venueId);
      if (now == null) return;
      // The addresses go into the copy that is sent. The screen keeps the
      // local paths until the save works, so a failed save (e.g. offline)
      // keeps the photo and the next save tries the upload again.
      await api.saveMenu(photos.applyTo(now));
      if (_disposed || uid != _uid) return;
      // On the menu as it is now: the manager may have changed it meanwhile.
      if (photos.local.isNotEmpty) _update(venueId, photos.applyTo);
      // Only now is it true that the dish was saved (without its photo).
      final note = photos.note;
      if (note != null) reportError(note);
    });
  }

  /// Uploads every dish photo of [venue] that is still a local file. It
  /// changes nothing on screen: the result says which address replaces
  /// which path ([_PhotoSwap.applyTo]). A photo that can't be uploaded is
  /// dropped from its dish when the swap is applied.
  ///
  /// The caller checks afterwards that the session is still the same.
  Future<_PhotoSwap> _uploadPhotos(Venue venue, String? uid) async {
    final local = {
      for (final m in venue.menu)
        if (m.photoPath != null && !m.photoPath!.startsWith('https://'))
          m.photoPath!,
    };
    final uploaded = <String, String>{};
    if (local.isEmpty) return _PhotoSwap(local, uploaded, null);

    final cloudinary = _cloudinary;
    if (cloudinary != null) {
      for (final path in local) {
        try {
          uploaded[path] = await cloudinary.upload(
            path,
            folder: CloudinaryApi.dishesFolder,
          );
        } on Exception {
          // Saved without this photo; said after the save.
        }
        if (_disposed || uid != _uid) break;
      }
    }

    final note = uploaded.length == local.length
        ? null
        : cloudinary == null
        ? "Saved without photo: photo uploads aren't set up."
        : "Saved without photo: couldn't upload it. Try adding it again.";
    return _PhotoSwap(local, uploaded, note);
  }

  /// Queues one save. It sends the venue as it is when the save runs (not
  /// when it was queued), so saves can't arrive out of order and the last
  /// one always matches the screen.
  ///
  /// Any failure (an Error too, e.g. a bad value read back) is caught, so
  /// one failed save never stops the saves after it.
  void _save(
    String venueId,
    String what,
    Future<void> Function(VenuesApi api, Venue venue) send,
  ) {
    final api = _api;
    if (api == null) return;
    final uid = _uid;
    _pendingSaves[venueId] = (_pendingSaves[venueId] ?? 0) + 1;
    _writes = _writes
        .then((_) => _runSave(api, venueId, what, uid, send))
        .catchError((Object e) => debugPrint('Save failed: $e'));
  }

  Future<void> _runSave(
    VenuesApi api,
    String venueId,
    String what,
    String? uid,
    Future<void> Function(VenuesApi api, Venue venue) send,
  ) async {
    try {
      if (_disposed || uid != _uid) return;
      final venue = tryById(venueId);
      if (venue == null) return;
      try {
        await send(api, venue);
      } catch (e) {
        if (e is! Exception) debugPrint('Save failed: $e');
        await _showSaved(api, venueId, uid);
        if (_disposed || uid != _uid) return;
        reportError("Couldn't save $what. Check your connection.");
        return;
      }
      if (!_disposed && uid == _uid) await _saveToCache();
    } finally {
      _pendingSaves[venueId] = (_pendingSaves[venueId] ?? 1) - 1;
    }
  }

  /// After a failed save: shows the database's copy of the venue again.
  /// If that can't be read either (offline, or a value it can't read),
  /// what is shown stays.
  Future<void> _showSaved(VenuesApi api, String venueId, String? uid) async {
    Venue? saved;
    try {
      saved = await api.fetchVenue(venueId);
    } catch (_) {
      saved = null;
    }
    if (saved == null || _disposed || uid != _uid) return;
    final fresh = saved;
    _venues = [
      for (final v in _venues)
        if (v.id == venueId) fresh else v,
    ];
  }

  // The venue's location and cover photo (manager).

  /// True while [setCoverPhoto] uploads.
  bool get uploadingCover => _uploadingCover;
  var _uploadingCover = false;

  /// Whether a manager can add a cover photo: only in live mode with
  /// Cloudinary set up (the database only takes `https://` addresses).
  bool get canAddCoverPhoto => _api != null && _cloudinary != null;

  /// Sets the venue's location to where the phone is now (the manager is
  /// at the venue) and saves it, so guests see how far away it is.
  ///
  /// Returns false when nothing changed: location off or denied, no
  /// [LocationService], or the venue can't be changed now ([canEdit]).
  Future<bool> setLocationHere(String venueId) async {
    final location = _location;
    if (location == null || _disposed || _locating || !canEdit) return false;
    final uid = _uid;
    _locating = true;
    notifyListeners();
    LatLng? here;
    try {
      here = await location.here();
    } finally {
      if (!_disposed) {
        _locating = false;
        notifyListeners();
      }
    }
    if (here == null || _disposed || uid != _uid) return false;
    return setLocationAt(venueId, here.lat, here.lng);
  }

  /// Sets the venue's location to a point the manager chose on the map,
  /// and saves it. Returns false when the venue can't be changed now.
  bool setLocationAt(String venueId, double lat, double lng) {
    if (_disposed || !canEdit) return false;
    if (!_edit(venueId, (v) => v.copyWith(lat: lat, lng: lng))) return false;
    _saveVenue(venueId);
    return true;
  }

  /// Uploads the photo at [path] to Cloudinary and makes it the venue's
  /// cover photo, then saves the venue.
  ///
  /// Throws what the upload throws (an `http.ClientException` offline, a
  /// [CloudinaryException] when refused), so the page can say so. Does
  /// nothing without Cloudinary ([canAddCoverPhoto]) or while the venue
  /// can't be changed.
  Future<void> setCoverPhoto(String venueId, String path) async {
    final cloudinary = _cloudinary;
    if (!canAddCoverPhoto || cloudinary == null || _disposed) return;
    if (_uploadingCover || !canEdit) return;
    final uid = _uid;
    _uploadingCover = true;
    notifyListeners();
    try {
      final url = await cloudinary.upload(
        path,
        folder: CloudinaryApi.venuesFolder,
      );
      if (_disposed || uid != _uid) return;
      if (_edit(venueId, (v) => v.copyWith(photoUrl: url))) {
        _saveVenue(venueId);
      }
    } finally {
      if (!_disposed) {
        _uploadingCover = false;
        notifyListeners();
      }
    }
  }

  void setNeedsPreorder(String venueId, bool value) {
    if (_edit(venueId, (v) => v.copyWith(needsPreorder: value))) {
      _saveVenue(venueId);
    }
  }

  /// What guests pay before the booking: nothing, a deposit or the whole
  /// pre-order share (#28). Saved at `venues/{id}/paymentPolicy`.
  void setPaymentPolicy(String venueId, PaymentPolicy policy) {
    if (_edit(venueId, (v) => v.copyWith(paymentPolicy: policy))) {
      _saveVenue(venueId);
    }
  }

  /// Zero means no deposit.
  void setDeposit(String venueId, Money deposit) {
    if (_edit(venueId, (v) => v.copyWith(deposit: deposit))) {
      _saveVenue(venueId);
    }
  }

  /// Where members send InstaPay transfers; empty text removes it.
  void setInstapay(String venueId, String address) {
    if (_edit(venueId, (v) => v.copyWith(instapay: address))) {
      _saveVenue(venueId);
    }
  }

  /// Working hours by day key ("mon" .. "sun"); a missing day is closed.
  void setHours(String venueId, Map<String, DayHours> hours) {
    if (_edit(venueId, (v) => v.copyWith(hours: hours))) {
      _saveVenue(venueId);
    }
  }

  /// Adds a new dish. The [draft]'s id is replaced with a new push id.
  void addMenuItem(String venueId, MenuItem draft) {
    final item = MenuItem(
      id: newPushId(),
      name: draft.name,
      price: draft.price,
      section: draft.section,
      description: draft.description,
      tags: draft.tags,
      available: draft.available,
      photoPath: draft.photoPath,
    );
    _updateMenu(venueId, (v) => v.copyWith(menu: [...v.menu, item]));
  }

  /// Changes the venue's menu on screen, then saves the menu. Does
  /// nothing while [canEdit] is false.
  void _updateMenu(String venueId, Venue Function(Venue) change) {
    if (_edit(venueId, change)) _saveMenu(venueId);
  }

  void updateMenuItem(String venueId, MenuItem item) {
    _updateMenu(
      venueId,
      (v) => v.copyWith(
        menu: [
          for (final m in v.menu)
            if (m.id == item.id) item else m,
        ],
      ),
    );
  }

  void setAvailable(String venueId, String itemId, bool available) {
    _updateMenu(
      venueId,
      (v) => v.copyWith(
        menu: [
          for (final m in v.menu)
            if (m.id == itemId) m.copyWith(available: available) else m,
        ],
      ),
    );
  }

  /// Removes a dish and returns where it was, so it can be put back (Undo).
  int removeMenuItem(String venueId, String itemId) {
    final index = _state
        .firstWhere((v) => v.id == venueId)
        .menu
        .indexWhere((m) => m.id == itemId);
    _updateMenu(
      venueId,
      (v) => v.copyWith(
        menu: [
          for (final m in v.menu)
            if (m.id != itemId) m,
        ],
      ),
    );
    return index;
  }

  /// Puts a removed dish back where it was. Does nothing when the menu
  /// already has it, e.g. a failed save showed the database's copy (with
  /// the dish) again before Undo was tapped.
  void restoreMenuItem(String venueId, MenuItem item, int index) {
    final venue = tryById(venueId);
    if (venue == null || venue.menu.any((m) => m.id == item.id)) return;
    _updateMenu(venueId, (v) {
      final menu = [...v.menu];
      menu.insert(index.clamp(0, menu.length), item);
      return v.copyWith(menu: menu);
    });
  }
}

/// Which uploaded address replaces which local photo path on a menu. A
/// local path with no address (its upload failed) is dropped.
class _PhotoSwap {
  const _PhotoSwap(this.local, this.uploaded, this.note);

  /// The local paths that were on the menu when the save started.
  final Set<String> local;
  final Map<String, String> uploaded;

  /// What to tell the manager once the menu is saved, or null.
  final String? note;

  Venue applyTo(Venue venue) {
    if (local.isEmpty) return venue;
    return venue.copyWith(
      menu: [
        for (final m in venue.menu)
          if (local.contains(m.photoPath))
            m.copyWith(
              photoPath: uploaded[m.photoPath],
              clearPhoto: uploaded[m.photoPath] == null,
            )
          else
            m,
      ],
    );
  }
}
