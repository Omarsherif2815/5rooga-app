import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/router.dart';

import '../helpers.dart';

/// #24: venue managers have a bell too, which opens the Notifications
/// screen (empty in the demo).
void main() {
  testWidgets('the bell on Bookings opens the Notifications screen', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.manage);

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();

    expect(find.text('No notifications'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('managers may open the Notifications screen', () {
    expect(memberOnlyRoutes.contains(Routes.notifications), isFalse);
  });
}
