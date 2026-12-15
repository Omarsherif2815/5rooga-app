import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/json.dart';
import '../models/models.dart';
import '../services/db_api.dart';

/// The Notifications screen: what the backend told this user
/// (`notifications/{uid}`), and how many of them are new.
///
/// An update is unread when it came after `users/{uid}/inboxSeenAt`, the
/// time of the newest update when the user last tapped "Mark all as read"
/// on the Notifications screen ([markAllRead]), and the user hasn't opened
/// it on its own (`users/{uid}/inboxRead/{id}`, [markRead]: tapping it in
/// the list or in the phone's notifications).
/// The unread count is the badge on the bell (Home for members, the app
/// bars of the manager's tabs for venue managers).
/// Without a database (demo mode and widget tests) there are no updates,
/// so the bell has no badge.
///
/// While someone is signed in the list is read again every [refreshEvery]
/// (#37), so the badge stays right even where push doesn't arrive (an
/// emulator without Google Play services). A push received with the app
/// open reloads it at once.
class NotificationsProvider extends ChangeNotifier {
  NotificationsProvider([
    this._db,
    this.refreshEvery = const Duration(seconds: 20),
  ]);

  /// How often the list is read again while signed in; zero = never.
  final Duration refreshEvery;
  Timer? _timer;

  /// How many updates the screen shows (the newest ones).
  static const maxShown = 50;

  final DbApi? _db;
  String? _uid;
  List<AppNotification> _items = const [];
  DateTime? _seenAt;
  Set<String> _readIds = const {};
  var _disposed = false;

  /// The newest updates first.
  List<AppNotification> get items => _items;

  /// True when [update] came after the user last marked all as read.
  bool isUnread(AppNotification update) {
    final seenAt = _seenAt;
    if (_readIds.contains(update.id)) return false;
    return seenAt == null || update.at.isAfter(seenAt);
  }

  /// How many updates are unread (the bell's badge).
  int get unreadCount => _items.where(isUnread).length;

  /// Called by the provider tree whenever the `AuthProvider` changes: a new
  /// user loads, sign-out empties the list. It runs during a build, so the
  /// work waits for a microtask.
  void useSession(Session? session) {
    if (_db == null) return;
    final uid = session?.uid;
    if (uid == _uid) return;
    _uid = uid;
    _timer?.cancel();
    _timer = null;
    if (uid != null && refreshEvery > Duration.zero) {
      _timer = Timer.periodic(refreshEvery, (_) => load());
    }
    Future.microtask(uid == null ? _clear : load);
  }

  void _clear() {
    _items = const [];
    _seenAt = null;
    _readIds = const {};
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
      final read = idSetFromJson(await db.get('users/$uid/inboxRead'));
      if (uid != _uid || _disposed) return; // signed out meanwhile
      final items = [
        for (final entry in json.entries)
          if (entry.value is Map)
            AppNotification.fromJson(entry.key, jsonMap(entry.value)),
      ]..sort((a, b) => b.at.compareTo(a.at));
      _items = items.take(maxShown).toList();
      _seenAt = seenAt is String ? DateTime.tryParse(seenAt) : null;
      // Reads that are still being saved stay read.
      _readIds = {...read, ..._readIds};
      notifyListeners();
    } on Exception {
      // Keep what is shown.
    }
  }

  /// "Mark all as read" on the Notifications screen (#32): marks every
  /// update as read, so the badge goes to 0 (one PATCH of `users/{uid}/inboxSeenAt`, only when there
  /// was something new). The time saved is the newest update's own time
  /// (the server's clock), not the phone's, so a phone clock that is off
  /// can't hide updates or leave them unread.
  Future<void> markAllRead() async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null) return;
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

  /// Marks the update [id] as read (it was opened), so the badge goes down
  /// by one. Saved as `users/{uid}/inboxRead/{id}`.
  Future<void> markRead(String id) async {
    final db = _db;
    final uid = _uid;
    if (db == null || uid == null || id.isEmpty || _disposed) return;
    if (_readIds.contains(id)) return;
    _readIds = {..._readIds, id};
    notifyListeners();
    try {
      await db.patch('users/$uid/inboxRead', {id: true});
    } on Exception {
      // Only the badge is affected: it comes back after the next restart.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
