import 'package:flutter/foundation.dart';

import '../models/json.dart';
import '../models/models.dart';
import '../services/db_api.dart';

/// The Notifications screen: what the backend told this user
/// (`notifications/{uid}`), and how many of them are new.
///
/// An update is unread when it came after `users/{uid}/inboxSeenAt`, the
/// time of the newest update the user saw on the Notifications screen ([markSeen]).
/// The unread count is the badge on Home's bell.
/// Without a database (demo mode and widget tests) there are no updates,
/// so the bell has no badge. Venue managers have no Notifications
/// screen (their Bookings list shows requests and cash to confirm),
/// so nothing is loaded for them.
class NotificationsProvider extends ChangeNotifier {
  NotificationsProvider([this._db]);

  /// How many updates the screen shows (the newest ones).
  static const maxShown = 50;

  final DbApi? _db;
  String? _uid;
  List<AppNotification> _items = const [];
  DateTime? _seenAt;
  var _disposed = false;

  /// The newest updates first.
  List<AppNotification> get items => _items;

  /// Updates that came after the user last opened the Notifications screen.
  int get unreadCount {
    final seenAt = _seenAt;
    if (seenAt == null) return _items.length;
    return _items.where((n) => n.at.isAfter(seenAt)).length;
  }

  /// Called by the provider tree whenever the `AuthProvider` changes: a new
  /// user loads, sign-out empties the list. It runs during a build, so the
  /// work waits for a microtask.
  void useSession(Session? session) {
    if (_db == null) return;
    final uid = session == null || session.isManager ? null : session.uid;
    if (uid == _uid) return;
    _uid = uid;
    Future.microtask(uid == null ? _clear : load);
  }

  void _clear() {
    _items = const [];
    _seenAt = null;
    if (!_disposed) notifyListeners();
  }

  /// Reads the updates and `inboxSeenAt`. On an error the old list stays
  /// (the screen keeps working).
  Future<void> load() async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) return;
    try {
      final json = jsonMap(await db.get('notifications/$uid'));
      final seenAt = await db.get('users/$uid/inboxSeenAt');
      if (uid != _uid || _disposed) return; // signed out meanwhile
      final items = [
        for (final entry in json.entries)
          if (entry.value is Map)
            AppNotification.fromJson(entry.key, jsonMap(entry.value)),
      ]..sort((a, b) => b.at.compareTo(a.at));
      _items = items.take(maxShown).toList();
      _seenAt = seenAt is String ? DateTime.tryParse(seenAt) : null;
      notifyListeners();
    } on Exception {
      // Keep what is shown.
    }
  }

  /// The Notifications screen has been opened: reads the newest updates, then marks them
  /// all as seen (one PATCH of `users/{uid}/inboxSeenAt`, only when there
  /// was something new). The time saved is the newest update's own time
  /// (the server's clock), not the phone's, so a phone clock that is off
  /// can't hide updates or leave them unread.
  Future<void> markSeen() async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) return;
    await load();
    if (unreadCount == 0 || uid != _uid || _disposed) return;
    final newest = _items.first.at.toUtc();
    _seenAt = newest;
    notifyListeners();
    try {
      await db.patch('users/$uid', {'inboxSeenAt': newest.toIso8601String()});
    } on Exception {
      // Only the badge is affected: it comes back after the next restart.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
