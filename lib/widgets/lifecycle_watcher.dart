import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../providers/notifications_provider.dart';
import '../providers/outings_provider.dart';
import '../providers/venues_provider.dart';

/// Follows the app going to the background and coming back (Lecture 4).
///
/// It wraps the MaterialApp, below the providers:
/// - `paused`: closes every live connection ([OutingsProvider.pauseLive]),
///   so a phone in a pocket keeps no sockets open. What is on screen stays.
/// - `resumed`: refreshes the sign-in token if it expires soon, then opens
///   the live connections again ([OutingsProvider.resumeLive]; each starts
///   with the whole value, so nothing missed is lost), reloads the
///   Notifications updates, then reloads the venues if they are older than 10 minutes.
///
/// In demo mode all of these do nothing.
class LifecycleWatcher extends StatefulWidget {
  const LifecycleWatcher({super.key, required this.child});

  final Widget child;

  @override
  State<LifecycleWatcher> createState() => _LifecycleWatcherState();
}

class _LifecycleWatcherState extends State<LifecycleWatcher>
    with WidgetsBindingObserver {
  /// False between `paused` and `resumed`.
  var _inFront = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
        _inFront = false;
        context.read<OutingsProvider>().pauseLive();
      case AppLifecycleState.resumed:
        if (_inFront) return;
        _inFront = true;
        unawaited(_resume());
      case AppLifecycleState.inactive ||
          AppLifecycleState.hidden ||
          AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _resume() async {
    final auth = context.read<AuthProvider>();
    final outings = context.read<OutingsProvider>();
    final venues = context.read<VenuesProvider>();
    final notifications = context.read<NotificationsProvider>();
    // A token that expired in the background would make every stream
    // start with a 401, so it is refreshed first. It never throws; offline
    // the streams retry by themselves.
    await auth.refreshIfNeeded();
    // Sent to the background again (or closed) while refreshing.
    if (!mounted || !_inFront) return;
    outings.resumeLive();
    // Updates that came while away (e.g. a tapped push) count on the badge.
    unawaited(notifications.load());
    await venues.refreshIfStale();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
