import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/app.dart';
import 'package:rooga/screens/profile/profile_screen.dart';

import '../helpers.dart';

void main() {
  Future<void> openPreview(WidgetTester tester) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(const RoogaApp());
    await tester.pumpAndSettle();

    // The app starts on Welcome; the preview is linked from Profile.
    expect(find.text('How will you use 5rooga?'), findsOneWidget);
    await tester.tap(find.text("I'm going out with friends"));
    await tester.pumpAndSettle();
    expect(find.text('Upcoming'), findsOneWidget);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    // The friend code card pushes the link below the fold.
    await tester.scrollUntilVisible(
      find.text('Theme preview'),
      200,
      scrollable: find.descendant(
        of: find.byType(ProfileScreen),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(find.text('Theme preview'));
    await tester.pumpAndSettle();
    expect(find.text('Theme preview'), findsOneWidget);
  }

  Brightness brightness(WidgetTester tester) =>
      Theme.of(tester.element(find.text('Theme preview'))).brightness;

  testWidgets('the preview toggles dark mode for the whole app', (
    tester,
  ) async {
    await openPreview(tester);
    final startDark = brightness(tester) == Brightness.dark;

    await tester.tap(
      find.byTooltip(
        startDark ? 'Switch to light mode' : 'Switch to dark mode',
      ),
    );
    await tester.pumpAndSettle();

    expect(brightness(tester) == Brightness.dark, !startDark);
  });

  testWidgets('the preview opens the outing and bill screens', (tester) async {
    await openPreview(tester);

    await tester.tap(find.text('Open the bill screen'));
    await tester.pumpAndSettle();
    expect(find.text('The bill'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open the outing screen'));
    await tester.pumpAndSettle();
    expect(find.text('Friday dinner'), findsOneWidget);
  });
}
