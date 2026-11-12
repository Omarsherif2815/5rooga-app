import 'package:flutter/material.dart';

import 'screens/bill/bill_screen.dart';
import 'screens/dev/theme_preview_screen.dart';
import 'screens/menu/menu_screen.dart';
import 'screens/new_outing/new_outing_screen.dart';
import 'screens/outing/outing_screen.dart';
import 'screens/shell/app_shell.dart';
import 'screens/venue/booking_detail_screen.dart';
import 'screens/venue/venue_shell.dart';
import 'screens/welcome/welcome_screen.dart';

/// Route names. Screens that need an id get it as the route's arguments,
/// e.g. `Navigator.pushNamed(context, Routes.outing, arguments: id)`.
abstract final class Routes {
  /// Where the app starts, and where logout goes: sign in as a member or a
  /// venue manager.
  static const auth = '/auth';

  // The member's four tabs.
  static const home = '/';
  static const explore = '/explore';
  static const inbox = '/inbox';
  static const profile = '/profile';

  /// Arguments: an optional venue id to start with (String?).
  static const newOuting = '/new-outing';

  /// Arguments: the outing id (String).
  static const outing = '/outing';

  /// Arguments: the outing id (String).
  static const bill = '/bill';

  /// Arguments: the outing id (String).
  static const menu = '/menu';

  // The venue manager's three tabs. Only managers may open /manage routes
  // (guarded in phase 1).
  static const manage = '/manage';
  static const manageMenu = '/manage/menu';
  static const manageSettings = '/manage/settings';

  /// Arguments: the outing id (String).
  static const manageBooking = '/manage/booking';

  /// Developer-only: the theme and shared widgets preview.
  static const themePreview = '/dev/theme';
}

/// Builds the page for a named route (used by MaterialApp.onGenerateRoute).
/// The [settings] (with any arguments, such as an outing id) go to the
/// route, and the screen reads them with `ModalRoute.of(context)`.
/// Route guards come here in phase 1: logged-out users go to [Routes.auth],
/// and only managers can open the /manage routes.
Route<dynamic> onGenerateRoute(RouteSettings settings) {
  final Widget page = switch (settings.name) {
    Routes.auth => const WelcomeScreen(),
    Routes.home => const MemberShell(),
    Routes.explore => const MemberShell(initialTab: MemberTab.explore),
    Routes.inbox => const MemberShell(initialTab: MemberTab.inbox),
    Routes.profile => const MemberShell(initialTab: MemberTab.profile),
    Routes.newOuting => const NewOutingScreen(),
    Routes.outing => const OutingScreen(),
    Routes.bill => const BillScreen(),
    Routes.menu => const MenuScreen(),
    Routes.manage => const VenueShell(),
    Routes.manageMenu => const VenueShell(initialTab: VenueTab.menu),
    Routes.manageSettings => const VenueShell(initialTab: VenueTab.venue),
    Routes.manageBooking => const BookingDetailScreen(),
    Routes.themePreview => const ThemePreviewScreen(),
    _ => const WelcomeScreen(),
  };
  return MaterialPageRoute<void>(settings: settings, builder: (_) => page);
}
