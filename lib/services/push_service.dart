import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app.dart' show messengerKey, navigatorKey;
import '../providers/auth_provider.dart';
import '../providers/notifications_provider.dart';
import '../providers/user_provider.dart';
import 'deep_links.dart';
import 'users_api.dart';

/// Runs when a push arrives while the app is in the background or closed
/// (registered in main() with `FirebaseMessaging.onBackgroundMessage`, as in
/// lecture 8). It must be a top-level function. Android already shows the
/// notification itself and the inbox lives in the database, so there is
/// nothing to store here: it only logs the event. The tap is handled by
/// [PushService] (`onMessageOpenedApp` / `getInitialMessage`).
@pragma('vm:entry-point')
Future<void> pushInBackground(RemoteMessage message) async {
  debugPrint(
    'Push in the background: ${message.data['event'] ?? message.messageId}',
  );
}

/// Push notifications (Firebase Cloud Messaging), live mode only.
///
/// main() starts it after the first frame, and only when
/// `Firebase.initializeApp` worked (`flutterfire configure` was run). It
/// never runs in demo mode or tests.
///
/// - Asks for permission (Android 13+ shows the "Allow notifications"
///   dialog) and saves this phone's token at `users/{uid}/fcmTokens` after
///   each sign-in and whenever Firebase gives a new token. Sign-out deletes
///   it ([AuthProvider.signOut]).
/// - App open: the message shows as a SnackBar with an "Open" action, and
///   the Notifications updates reload.
/// - App in the background or closed: the system shows the notification;
///   tapping it opens its page ([openFromPayload]).
class PushService {
  PushService(this._auth, this._users);

  final AuthProvider _auth;
  final UsersApi _users;
  final _messaging = FirebaseMessaging.instance;

  Future<void> start() async {
    try {
      // Tapped messages first, so a tap that started the app opens its
      // page at once, not after the permission dialog and the token save.
      FirebaseMessaging.onMessage.listen(_showBanner);
      FirebaseMessaging.onMessageOpenedApp.listen(_open);
      // The notification that started the app (it was closed).
      final first = await _messaging.getInitialMessage();
      if (first != null) _open(first);

      // Android 13+ needs POST_NOTIFICATIONS in AndroidManifest.xml for
      // this dialog to show at all. If asking fails, the token is still
      // saved below (the user can allow notifications in Android settings).
      try {
        final settings = await _messaging.requestPermission();
        debugPrint('Push permission: ${settings.authorizationStatus.name}');
      } on Object catch (e) {
        debugPrint('Asking for push permission failed: $e');
      }
      _auth.addListener(_saveToken);
      // getToken/onTokenRefresh give the registration token the backend
      // sends to (sendEachForMulticast). firebase_messaging 17 marks them
      // deprecated in favour of register()/onRegistered, which give an
      // installation id instead; the backend doesn't use those.
      // ignore: deprecated_member_use
      _messaging.onTokenRefresh.listen(_saveToken);
      // Not awaited: saving goes over the network and nothing waits for it.
      unawaited(_saveToken());
    } on Object catch (e) {
      // E.g. no Google Play services on this phone: no push, nothing else
      // changes.
      debugPrint('Push notifications are off: $e');
    }
  }

  /// Saves the token for whoever is signed in now, once per sign-in (and
  /// again when Firebase gives a new [token]).
  Future<void> _saveToken([String? token]) async {
    try {
      final session = _auth.session;
      if (session == null || _auth.needsProfile) return;
      // ignore: deprecated_member_use
      final current = token ?? await _messaging.getToken();
      if (current == null || current == _auth.pushToken) return;
      await _users.saveFcmToken(session.uid, current);
      debugPrint('Push token saved at users/${session.uid}/fcmTokens');
      // Still the same person (not signed out while saving)?
      if (_auth.session?.uid == session.uid) _auth.pushToken = current;
    } on Object catch (e) {
      debugPrint('Saving the push token failed: $e');
    }
  }

  /// Opens the page of a tapped push and marks its update read (the
  /// backend sends the update's id as `id`).
  void _open(RemoteMessage message) {
    final id = message.data['id'];
    final notifications = navigatorKey.currentContext
        ?.read<NotificationsProvider>();
    if (id is String && notifications != null) {
      // On a cold start the list may not be loaded yet; markRead saves it
      // anyway, and the next load keeps it read.
      unawaited(notifications.markRead(id));
    }
    openFromPayload(message.data, auth: _auth);
  }

  void _showBanner(RemoteMessage message) {
    final context = navigatorKey.currentContext;
    context?.read<NotificationsProvider>().load();
    // A friend request or an accepted one changes the friends list.
    if ('${message.data['event']}'.startsWith('friend')) {
      unawaited(context?.read<UserProvider>().refreshFriends());
    }
    messengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(message.notification?.title ?? 'You have a new update'),
        action: SnackBarAction(label: 'Open', onPressed: () => _open(message)),
      ),
    );
  }
}
