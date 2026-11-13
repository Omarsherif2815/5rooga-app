import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/screens/venue/dish_editor_sheet.dart';
import 'package:rooga/services/cloudinary_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/venues_api.dart';
import 'package:rooga/theme/app_theme.dart';

import '../helpers.dart';

void main() {
  final db = DbApi(
    baseUrl: 'https://rooga-test.firebaseio.com',
    client: MockClient((_) async => fail('no request expected')),
  );
  final noNetwork = MockClient((_) async => fail('no upload expected'));

  /// Opens the dish editor for a new dish over [venues].
  Future<void> openEditor(
    WidgetTester tester,
    VenuesProvider venues, {
    ThemeMode mode = ThemeMode.light,
  }) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: venues,
        child: MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDishEditor(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('live without Cloudinary hides the photo button with a note '
        '(${mode.name})', (tester) async {
      await openEditor(
        tester,
        VenuesProvider([FakeData.cafeNile], VenuesApi(db)),
        mode: mode,
      );
      expect(find.text('Add a dish'), findsOneWidget);
      expect(find.text('Add a photo'), findsNothing);
      expect(find.text('Dish photos aren\'t set up yet.'), findsOneWidget);
    });
  }

  testWidgets('live with Cloudinary offers the photo button', (tester) async {
    final cloudinary = CloudinaryApi(
      cloudName: 'demo-cloud',
      uploadPreset: 'rooga_unsigned',
      client: noNetwork,
    );
    await openEditor(
      tester,
      VenuesProvider([FakeData.cafeNile], VenuesApi(db), cloudinary),
    );
    expect(find.text('Add a photo'), findsOneWidget);
    expect(find.text('Dish photos aren\'t set up yet.'), findsNothing);
  });

  testWidgets('demo mode offers the photo button', (tester) async {
    await openEditor(tester, VenuesProvider());
    expect(find.text('Add a photo'), findsOneWidget);
  });
}
