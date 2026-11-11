import 'package:go_router/go_router.dart';

import 'features/bill/bill_screen.dart';
import 'features/dev/theme_preview_screen.dart';
import 'features/outing/outing_screen.dart';

abstract final class Routes {
  /// Temporary: the theme preview is the start screen until Home exists.
  static const themePreview = '/';
  static const outing = '/outing';
  static const bill = '/bill';
}

GoRouter createRouter({String initialLocation = Routes.themePreview}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: Routes.themePreview,
        builder: (context, state) => const ThemePreviewScreen(),
      ),
      GoRoute(
        path: Routes.outing,
        builder: (context, state) => const OutingScreen(),
      ),
      GoRoute(
        path: Routes.bill,
        builder: (context, state) => const BillScreen(),
      ),
    ],
  );
}
