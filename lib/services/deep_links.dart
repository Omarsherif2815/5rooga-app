import 'package:flutter/widgets.dart';

import '../app.dart' show navigatorKey;
import '../providers/auth_provider.dart';
import '../router.dart';

/// The pages a push message may open. All but Friends and the
/// Notifications screen need the outing's id.
const linkRoutes = {
  Routes.outing,
  Routes.bill,
  Routes.menu,
  Routes.manageBooking,
  Routes.notifications,
  Routes.friends,
};

/// The page for a push message's data (`{route, outingId, event}`), with
/// the outing id as its arguments. A route that isn't in [linkRoutes], or
/// one without an outing id, opens the Notifications screen instead.
/// Friend requests open Friends, where they are accepted or declined.
RouteSettings routeFor(Map<String, dynamic> data) {
  final route = data['route'];
  if (route == Routes.friends) return const RouteSettings(name: Routes.friends);
  final outingId = data['outingId'];
  final ok =
      linkRoutes.contains(route) &&
      route != Routes.notifications &&
      outingId is String &&
      outingId.isNotEmpty;
  if (!ok) return const RouteSettings(name: Routes.notifications);
  return RouteSettings(name: route as String, arguments: outingId);
}

/// Opens the page for a tapped push message.
///
/// While nobody is signed in yet (or the profile step is still open), the
/// link waits in [AuthProvider.pendingLink]; [openPendingLink] opens it
/// after sign-in. The route guards still apply: a page the signed-in user
/// may not open (e.g. `/manage/booking` for a member) is not opened.
void openFromPayload(
  Map<String, dynamic> data, {
  required AuthProvider auth,
  NavigatorState? navigator,
}) {
  final nav = navigator ?? navigatorKey.currentState;
  if (nav == null || !auth.isSignedIn || auth.needsProfile) {
    auth.pendingLink = data;
    return;
  }
  final settings = routeFor(data);
  if (guardRoute(settings.name, auth) != settings.name) return;
  nav.pushNamed(settings.name!, arguments: settings.arguments);
}

/// Opens the link that waited for sign-in, if there is one (called by
/// [SessionRedirect] after the session changes).
void openPendingLink(AuthProvider auth, NavigatorState navigator) {
  final link = auth.pendingLink;
  if (link == null || !auth.isSignedIn || auth.needsProfile) return;
  auth.pendingLink = null;
  openFromPayload(link, auth: auth, navigator: navigator);
}
