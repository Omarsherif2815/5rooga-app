import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'features/bill/bill_screen.dart';
import 'features/dev/theme_preview_screen.dart';
import 'features/home/home_screen.dart';
import 'features/outing/outing_screen.dart';
import 'features/shell/app_shell.dart';
import 'features/shell/coming_soon_screen.dart';

abstract final class Routes {
  static const home = '/';
  static const explore = '/explore';
  static const inbox = '/inbox';
  static const profile = '/profile';
  static const outing = '/outing';
  static const bill = '/bill';

  /// Developer-only: the theme and shared widgets preview.
  static const themePreview = '/dev/theme';
}

GoRouter createRouter({String initialLocation = Routes.home}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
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
                builder: (context, state) =>
                    const ComingSoonScreen(title: 'Explore'),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.inbox,
                builder: (context, state) =>
                    const ComingSoonScreen(title: 'Inbox'),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.profile,
                builder: (context, state) => ComingSoonScreen(
                  title: 'Profile',
                  extra: Builder(
                    builder: (context) => TextButton(
                      onPressed: () => context.push(Routes.themePreview),
                      child: const Text('Open the theme preview'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      // Full-screen pages, shown above the tabs.
      GoRoute(
        path: Routes.outing,
        builder: (context, state) => const OutingScreen(),
      ),
      GoRoute(
        path: Routes.bill,
        builder: (context, state) => const BillScreen(),
      ),
      GoRoute(
        path: Routes.themePreview,
        builder: (context, state) => const ThemePreviewScreen(),
      ),
    ],
  );
}
