import 'package:go_router/go_router.dart';

import 'features/bill/bill_screen.dart';
import 'features/dev/theme_preview_screen.dart';
import 'features/explore/explore_screen.dart';
import 'features/home/home_screen.dart';
import 'features/inbox/inbox_screen.dart';
import 'features/menu/menu_screen.dart';
import 'features/new_outing/new_outing_screen.dart';
import 'features/outing/outing_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/shell/app_shell.dart';
import 'features/venue/booking_detail_screen.dart';
import 'features/venue/bookings_screen.dart';
import 'features/venue/venue_menu_screen.dart';
import 'features/venue/venue_settings_screen.dart';
import 'features/venue/venue_shell.dart';
import 'features/welcome/welcome_screen.dart';

abstract final class Routes {
  /// Where the app starts: choose member or venue manager.
  static const welcome = '/welcome';
  static const home = '/';
  static const explore = '/explore';
  static const inbox = '/inbox';
  static const profile = '/profile';
  static const newOuting = '/new-outing';

  static String outing(String id) => '/outing/$id';
  static String bill(String id) => '/outing/$id/bill';
  static String menu(String id) => '/outing/$id/menu';

  // Venue manager side (demo: switched to from Profile).
  static const venue = '/venue';
  static const venueMenu = '/venue/menu';
  static const venueSettings = '/venue/settings';
  static String venueBooking(String id) => '/venue/booking/$id';

  /// Developer-only: the theme and shared widgets preview.
  static const themePreview = '/dev/theme';
}

GoRouter createRouter({String initialLocation = Routes.home}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: Routes.welcome,
        builder: (context, state) => const WelcomeScreen(),
      ),
      // The four tabs, each keeping its own history.
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.explore,
                builder: (context, state) => const ExploreScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.inbox,
                builder: (context, state) => const InboxScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.profile,
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      // The venue manager's three tabs.
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => VenueShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.venue,
                builder: (context, state) => const BookingsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.venueMenu,
                builder: (context, state) => const VenueMenuScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.venueSettings,
                builder: (context, state) => const VenueSettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/venue/booking/:id',
        builder: (context, state) =>
            BookingDetailScreen(outingId: state.pathParameters['id']!),
      ),
      // Full-screen pages, shown above the tabs.
      GoRoute(
        path: Routes.newOuting,
        builder: (context, state) =>
            NewOutingScreen(placeId: state.uri.queryParameters['place']),
      ),
      GoRoute(
        path: '/outing/:id',
        builder: (context, state) =>
            OutingScreen(outingId: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'bill',
            builder: (context, state) =>
                BillScreen(outingId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: 'menu',
            builder: (context, state) =>
                MenuScreen(outingId: state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: Routes.themePreview,
        builder: (context, state) => const ThemePreviewScreen(),
      ),
    ],
  );
}
