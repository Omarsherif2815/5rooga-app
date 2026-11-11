import 'package:go_router/go_router.dart';

import 'features/bill/bill_screen.dart';
import 'features/dev/theme_preview_screen.dart';

abstract final class Routes {
  /// Temporary: the theme preview is the start screen until Home exists.
  static const themePreview = '/';
  static const bill = '/bill';
}

GoRouter createRouter() {
  return GoRouter(
    initialLocation: Routes.themePreview,
    routes: [
      GoRoute(
        path: Routes.themePreview,
        builder: (context, state) => const ThemePreviewScreen(),
      ),
      GoRoute(
        path: Routes.bill,
        builder: (context, state) => const BillScreen(),
      ),
    ],
  );
}
