import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/app.dart';

void main() {
  testWidgets('the app opens on the theme preview and toggles dark mode', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: RoogaApp()));
    await tester.pumpAndSettle();

    expect(find.text('Theme preview'), findsOneWidget);
    final startDark =
        Theme.of(tester.element(find.text('Theme preview'))).brightness ==
        Brightness.dark;

    await tester.tap(
      find.byTooltip(
        startDark ? 'Switch to light mode' : 'Switch to dark mode',
      ),
    );
    await tester.pumpAndSettle();

    final nowDark =
        Theme.of(tester.element(find.text('Theme preview'))).brightness ==
        Brightness.dark;
    expect(nowDark, !startDark);
  });

  testWidgets('the preview opens the bill screen', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: RoogaApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open the bill screen'));
    await tester.pumpAndSettle();

    expect(find.text('The bill'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
  });
}
