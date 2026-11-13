import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'models/session.dart';
import 'providers/auth_provider.dart';
import 'screens/bill/bill_screen.dart';
import 'screens/dev/theme_preview_screen.dart';
import 'screens/explore/venue_screen.dart';
import 'screens/menu/menu_screen.dart';
import 'screens/new_outing/new_outing_screen.dart';
import 'screens/outing/outing_screen.dart';
import 'screens/shell/app_shell.dart';
import 'screens/rewards/rewards_screen.dart';
import 'screens/venue/booking_detail_screen.dart';
import 'screens/venue/venue_setup_screen.dart';
import 'screens/venue/venue_shell.dart';
import 'screens/welcome/auth_form_screen.dart';
import 'screens/welcome/welcome_screen.dart';
import 'services/deep_links.dart';

/// Route names. Screens that need an id get it as the route's arguments,
/// e.g. `Navigator.pushNamed(context, Routes.outing, arguments: id)`.
abstract final class Routes {
  /// Where the app starts, and where logout goes: sign in as a member or a
  /// venue manager.
  static const auth = '/auth';

  /// Sign in or create an account (live mode only).
  /// Arguments: the role picked on Welcome (UserRole?, member by default).
  static const authForm = '/auth/form';

  // The member's four tabs.
  static const home = '/';
  static const explore = '/explore';
  static const inbox = '/inbox';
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

  /// The points balance and history.
  static const rewards = '/rewards';

  // The venue manager's three tabs. Only managers may open /manage routes
  // (see [guardRoute]).
  static const manage = '/manage';
  static const manageMenu = '/manage/menu';
  static const manageSettings = '/manage/settings';

  /// Link a venue to a manager's account. A manager without a venue is
  /// sent here from every /manage route.
  static const manageSetup = '/manage/setup';

  /// Arguments: the outing id (String).
  static const manageBooking = '/manage/booking';

  /// Developer-only: the theme and shared widgets preview.
  static const themePreview = '/dev/theme';
}

/// The home page for a signed-in [session]: a venue manager's venue (or
/// the venue setup while they have none), or the member's Home.
String homeRouteFor(Session session) {
  if (!session.isManager) return Routes.home;
  return session.venueId == null ? Routes.manageSetup : Routes.manage;
}

/// Routes only members may open. A manager who opens one gets their own
/// home instead.
const memberOnlyRoutes = {
  Routes.home,
  Routes.explore,
  Routes.inbox,
  Routes.profile,
  Routes.newOuting,
  Routes.venue,
  Routes.outing,
  Routes.bill,
  Routes.menu,
  Routes.rewards,
};

/// True for [root] itself and every route below it (`/manage/menu` is
/// under `/manage`, `/managers` is not).
bool _isUnder(String name, String root) =>
    name == root || name.startsWith('$root/');

/// The route whose page is shown when [name] is opened (the route guards).
///
/// - Signed out: only the `/auth` pages; anything else shows Welcome.
/// - Signed in without a profile ([AuthProvider.needsProfile]): every page
///   shows the form's name and role step.
/// - Signed in: the `/auth` pages show the role's home.
/// - `/manage` pages are for managers only; members get Home. A manager
///   without a venue gets the venue setup, and one with a venue gets the
///   venue instead of the setup.
/// - Member pages opened by a manager show the manager's home.
///
/// Without [auth], or in demo mode, nothing is guarded.
String? guardRoute(String? name, AuthProvider? auth) {
  if (auth == null || auth.isDemo || name == null) return name;
  final session = auth.session;
  final isAuthPage = _isUnder(name, Routes.auth);
  if (session == null) return isAuthPage ? name : Routes.auth;
  if (auth.needsProfile) return Routes.authForm;

  final home = homeRouteFor(session);
  if (isAuthPage) return home;
  if (_isUnder(name, Routes.manage)) {
    if (!session.isManager) return Routes.home;
    if (session.venueId == null) return Routes.manageSetup;
    if (name == Routes.manageSetup) return Routes.manage;
    return name;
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
    Routes.auth => const WelcomeScreen(),
    Routes.authForm => const AuthFormScreen(),
    Routes.home => const MemberShell(),
    Routes.explore => const MemberShell(initialTab: MemberTab.explore),
    Routes.inbox => const MemberShell(initialTab: MemberTab.inbox),
    Routes.profile => const MemberShell(initialTab: MemberTab.profile),
    Routes.newOuting => const NewOutingScreen(),
    Routes.venue => const VenueScreen(),
    Routes.outing => const OutingScreen(),
    Routes.bill => const BillScreen(),
    Routes.menu => const MenuScreen(),
    Routes.rewards => const RewardsScreen(),
    Routes.manage => const VenueShell(),
    Routes.manageMenu => const VenueShell(initialTab: VenueTab.menu),
    Routes.manageSettings => const VenueShell(initialTab: VenueTab.venue),
    Routes.manageSetup => const VenueSetupScreen(),
    Routes.manageBooking => const BookingDetailScreen(),
    Routes.themePreview => const ThemePreviewScreen(),
    _ => const WelcomeScreen(),
  };
  return MaterialPageRoute<void>(settings: settings, builder: (_) => page);
}

/// Signs out and goes back to Welcome, removing every page below it, so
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
/// button: a refused token refresh signs out (→ Welcome), a restore that
/// finished late, or [AuthProvider.syncProfile] finding a missing profile
/// (→ the name and role step) or a venue (→ the venue's pages).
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
