import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/app.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/screens/venue/my_venue.dart';
import 'package:rooga/theme/app_theme.dart';

import '../helpers.dart';

void main() {
  testWidgets('a finished load without the venue offers Retry', (tester) async {
    // Loaded (no database: always loaded), not loading, no error, and the
    // venue isn't there. It must not spin forever.
    usePhoneScreen(tester);
    await tester.pumpWidget(
      AppProviders(
        venues: VenuesProvider(const []),
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const VenueNotLoaded(title: 'Bookings'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text("Couldn't find your venue. Try again."), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Retry'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
