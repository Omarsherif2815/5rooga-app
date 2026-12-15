import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'models/session.dart';
import 'providers/auth_provider.dart';
import 'screens/bill/bill_screen.dart';
import 'screens/explore/venue_screen.dart';
import 'screens/menu/menu_screen.dart';
import 'screens/new_outing/new_outing_screen.dart';
import 'screens/notifications/notifications_screen.dart';
import 'screens/outing/outing_screen.dart';
import 'screens/profile/friends_screen.dart';
import 'screens/shell/app_shell.dart';
import 'screens/rewards/rewards_screen.dart';
import 'screens/venue/booking_detail_screen.dart';
import 'screens/venue/pick_location_screen.dart';
import 'screens/venue/venue_shell.dart';
import 'screens/welcome/auth_form_screen.dart';
import 'screens/welcome/complete_profile_screen.dart';
import 'screens/welcome/sign_up_screen.dart';
import 'services/deep_links.dart';

/// Route names. Screens that need an id get it as the route's arguments,
/// e.g. `Navigator.pushNamed(context, Routes.outing, arguments: id)`.
abstract final class Routes {
  /// Where the app starts, and where logout goes: sign in. In the demo it
  /// offers "Try the demo as Youssef" or "as Café Nile" instead.
  static const auth = '/auth';

  /// Create a member account (from the sign-in page; the admin gives
  /// managers their account).
  static const signUp = '/sign-up';

  /// "Complete your profile" after the first sign-up (change #31): the
  /// mobile number (required), photo, favourite places and dietary notes.
  /// The route guards open it while [AuthProvider.needsMobile] is true.
  static const completeProfile = '/complete-profile';

  // The member's four tabs.
  static const home = '/';
  static const explore = '/explore';
  static const outings = '/outings';
  static const profile = '/profile';

  /// Arguments: an optional venue id to start with (String?).
  static const newOuting = '/new-outing';

  /// A place's details and menu. Arguments: the venue id (String).
  static const venue = '/venue';

  /// Arguments: the outing id (String).
  static const outing = '/outing';

  /// Arguments: the outing id (String).
  static const bill = '/bill';

  /// Arguments: the outing id (String).
  static const menu = '/menu';

  /// Every update the backend sent (opened from the bell on Home).
  static const notifications = '/notifications';

  /// The points balance and history.
  static const rewards = '/rewards';

  /// Friends, friend requests and blocked people (from Profile).
  static const friends = '/friends';

  // The venue manager's three tabs. Only managers may open /manage routes
  // (see [guardRoute]).
  static const manage = '/manage';
  static const manageMenu = '/manage/menu';
  static const manageSettings = '/manage/settings';

  /// Choose the venue's place on a map. Arguments: the venue id (String).
  static const manageMap = '/manage/map';

  /// Arguments: the outing id (String).
  static const manageBooking = '/manage/booking';
}

/// The home page for a signed-in [session]: a venue manager's venue, or
/// the member's Home. The role (and the manager's venue) come from
/// `users/{uid}`, which the admin sets up for managers.
String homeRouteFor(Session session) =>
    session.isManager ? Routes.manage : Routes.home;

/// Where a screen goes right after signing in or up: the sign-in page's
/// profile step, "Complete your profile", or the role's home.
String nextRouteAfterAuth(AuthProvider auth) {
  final session = auth.session;
  if (session == null || auth.needsProfile) return Routes.auth;
  if (auth.needsMobile) return Routes.completeProfile;
  return homeRouteFor(session);
}

/// Routes only members may open. A manager who opens one gets their own
/// home instead.
const memberOnlyRoutes = {
  Routes.home,
  Routes.explore,
  Routes.outings,
  Routes.profile,
  Routes.newOuting,
  Routes.venue,
  Routes.outing,
  Routes.bill,
  Routes.menu,
  Routes.rewards,
  Routes.friends,
};

/// True for [root] itself and every route below it (`/manage/menu` is
/// under `/manage`, `/managers` is not).
bool _isUnder(String name, String root) =>
    name == root || name.startsWith('$root/');

/// The route whose page is shown when [name] is opened (the route guards).
///
/// - Signed out: the sign-up page opens; anything else shows the sign-in
///   page (`/auth`).
/// - Signed in without a profile ([AuthProvider.needsProfile]): every page
///   shows the sign-in page's name step.
/// - A member without a mobile ([AuthProvider.needsMobile]): every page
///   shows "Complete your profile".
/// - Signed in: `/auth`, `/sign-up` and `/complete-profile` show the
///   role's home.
/// - `/manage` pages are for managers only; members get Home.
/// - Member pages opened by a manager show the manager's home.
///
/// Without [auth], or in demo mode, nothing is guarded.
String? guardRoute(String? name, AuthProvider? auth) {
  if (auth == null || auth.isDemo || name == null) return name;
  final session = auth.session;
  if (session == null) return name == Routes.signUp ? name : Routes.auth;
  if (auth.needsProfile) return Routes.auth;
  if (auth.needsMobile && !session.isManager) return Routes.completeProfile;

  final home = homeRouteFor(session);
  if (name == Routes.auth ||
      name == Routes.signUp ||
      name == Routes.completeProfile) {
    return home;
  }
  if (_isUnder(name, Routes.manage)) {
    return session.isManager ? name : Routes.home;
  }
  if (session.isManager && memberOnlyRoutes.contains(name)) return home;
  return name;
}

/// Builds the page for a named route (used by MaterialApp.onGenerateRoute).
/// The [settings] (with any arguments, such as an outing id) go to the
/// route, and the screen reads them with `ModalRoute.of(context)`.
///
/// With [auth] (the app passes it), the route guards in [guardRoute]
/// decide which page is built; the route keeps the name it was opened with.
Route<dynamic> onGenerateRoute(RouteSettings settings, {AuthProvider? auth}) {
  final Widget page = switch (guardRoute(settings.name, auth)) {
    Routes.auth => const AuthFormScreen(),
    Routes.signUp => const SignUpScreen(),
    Routes.completeProfile => const CompleteProfileScreen(),
    Routes.home => const MemberShell(),
    Routes.explore => const MemberShell(initialTab: MemberTab.explore),
    Routes.outings => const MemberShell(initialTab: MemberTab.outings),
    Routes.notifications => const NotificationsScreen(),
    Routes.profile => const MemberShell(initialTab: MemberTab.profile),
    Routes.newOuting => const NewOutingScreen(),
    Routes.venue => const VenueScreen(),
    Routes.outing => const OutingScreen(),
    Routes.bill => const BillScreen(),
    Routes.menu => const MenuScreen(),
    Routes.rewards => const RewardsScreen(),
    Routes.friends => const FriendsScreen(),
    Routes.manage => const VenueShell(),
    Routes.manageMenu => const VenueShell(initialTab: VenueTab.menu),
    Routes.manageSettings => const VenueShell(initialTab: VenueTab.venue),
    Routes.manageBooking => const BookingDetailScreen(),
    Routes.manageMap => const PickLocationScreen(),
    _ => const AuthFormScreen(),
  };
  return MaterialPageRoute<void>(settings: settings, builder: (_) => page);
}

/// Signs out and goes back to the sign-in page, removing every page below it, so
/// Back cannot return to the signed-in pages. In demo mode only the
/// navigation happens (the demo is always signed in).
Future<void> signOutAndLeave(BuildContext context) async {
  final navigator = Navigator.of(context);
  await context.read<AuthProvider?>()?.signOut();
  navigator.pushNamedAndRemoveUntil(Routes.auth, (_) => false);
}

/// Remembers the pages on the navigator (not dialogs or sheets), so
/// [SessionRedirect] knows which page is showing.
class PageObserver extends NavigatorObserver {
  final _pages = <Route<dynamic>>[];

  /// The name the top page was opened with (the nearest page with a name).
  String? get topName {
    for (final route in _pages.reversed) {
      final name = route.settings.name;
      if (name != null) return name;
    }
    return null;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) _pages.add(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _pages.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _pages.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _pages.indexOf(oldRoute);
    if (index >= 0) _pages.removeAt(index);
    if (newRoute is PageRoute) {
      _pages.insert(index >= 0 ? index : _pages.length, newRoute);
    }
  }
}

/// Moves to the right page when the session changes by itself, not from a
/// button: a refused token refresh signs out (→ sign in), a restore that
/// finished late, or [AuthProvider.syncProfile] finding a missing profile
/// (→ the name step), a member without a mobile (→ "Complete your
/// profile") or a new role (→ that role's home).
///
/// After each change it waits for the frame, so a screen that navigates
/// itself after signing in or out goes first. Then, if the route guards no
/// longer allow the top page ([guardRoute]), it opens the page they pick,
/// with nothing below. A push message tapped before sign-in
/// ([AuthProvider.pendingLink]) opens on top afterwards. Demo mode never
/// changes, so nothing happens there.
class SessionRedirect extends StatefulWidget {
  const SessionRedirect({
    super.key,
    required this.auth,
    required this.navigatorKey,
    required this.pages,
    required this.child,
  });

  final AuthProvider auth;
  final GlobalKey<NavigatorState> navigatorKey;
  final PageObserver pages;
  final Widget child;

  @override
  State<SessionRedirect> createState() => _SessionRedirectState();
}

class _SessionRedirectState extends State<SessionRedirect> {
  var _waiting = false;

  @override
  void initState() {
    super.initState();
    widget.auth.addListener(_changed);
  }

  @override
  void didUpdateWidget(SessionRedirect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.auth != widget.auth) {
      oldWidget.auth.removeListener(_changed);
      widget.auth.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.auth.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (widget.auth.isDemo || _waiting) return;
    _waiting = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _waiting = false;
        _check();
      })
      ..ensureVisualUpdate();
  }

  void _check() {
    if (!mounted) return;
    final navigator = widget.navigatorKey.currentState;
    final name = widget.pages.topName;
    if (navigator == null || name == null) return;
    final target = guardRoute(name, widget.auth);
    if (target != null && target != name) {
      navigator.pushNamedAndRemoveUntil(target, (_) => false);
    }
    // A push message tapped before sign-in opens now.
    openPendingLink(widget.auth, navigator);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
