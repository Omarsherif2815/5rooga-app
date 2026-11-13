import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:rooga/app.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/venues_api.dart';
import 'package:rooga/theme/app_theme.dart';
import 'package:rooga/widgets/error_snack_listener.dart';

void main() {
  testWidgets('the app puts the listener on every page', (tester) async {
    await tester.pumpWidget(const RoogaApp());
    await tester.pumpAndSettle();
    expect(find.byType(ErrorSnackListener), findsOneWidget);
    expect(messengerKey.currentState, isNotNull);
  });

  testWidgets('a failed save shows its message once, on any page', (
    tester,
  ) async {
    // Every request fails: the save and the re-read.
    final db = DbApi(
      baseUrl: 'https://rooga-test.firebaseio.com',
      client: MockClient((_) async => http.Response('{"error":"down"}', 503)),
    );
    final venues = VenuesProvider([FakeData.cafeNile], VenuesApi(db));
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: venues,
        child: MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: ThemeMode.dark,
          scaffoldMessengerKey: messengerKey,
          builder: (context, child) =>
              ErrorSnackListener(messengerKey: messengerKey, child: child!),
          home: const Scaffold(body: Text('Menu')),
        ),
      ),
    );

    final dish = FakeData.cafeNile.menu.first;
    venues.setAvailable('cafe-nile', dish.id, false);
    await tester.runAsync(() => venues.pendingWrites);
    await tester.pump();

    const message = "Couldn't save the menu. Check your connection.";
    expect(find.text(message), findsOneWidget);
    expect(venues.lastError, isNull, reason: 'shown, so cleared');
    // Offline: the database copy can't be read, so the change stays shown.
    expect(venues.byId('cafe-nile').menu.first.available, isFalse);

    // Another change notifies again, but the message isn't shown twice.
    venues.addVenue(FakeData.cafeNile);
    // Let the SnackBar finish showing, time out (4 s) and hide.
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(message), findsNothing);
  });
}
