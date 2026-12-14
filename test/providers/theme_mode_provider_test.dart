import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/app.dart';
import 'package:rooga/providers/theme_mode_provider.dart';
import 'package:rooga/router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

void main() {
  group('ThemeModeProvider', () {
    test('light by default, a saved choice is read back', () async {
      SharedPreferences.setMockInitialValues({});
      final fresh = ThemeModeProvider();
      await fresh.load();
      expect(fresh.mode, ThemeMode.light);

      await fresh.setMode(ThemeMode.system);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(ThemeModeProvider.prefsKey), 'system');

      final next = ThemeModeProvider();
      await next.load();
      expect(next.mode, ThemeMode.system);
    });

    test('a choice made while loading is kept', () async {
      SharedPreferences.setMockInitialValues({
        ThemeModeProvider.prefsKey: 'dark',
      });
      final theme = ThemeModeProvider();
      final loading = theme.load();
      await theme.setMode(ThemeMode.light);
      await loading;
      expect(theme.mode, ThemeMode.light);
    });
  });

  testWidgets('Profile › Theme switches the whole app and remembers it', (
    tester,
  ) async {
    usePhoneScreen(tester);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const FiveRoogaApp(initialRoute: Routes.profile));
    await tester.pumpAndSettle();

    Brightness brightness() =>
        Theme.of(tester.element(find.text('Theme'))).brightness;
    expect(brightness(), Brightness.light);

    await tester.tap(find.text('DARK'));
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(ThemeModeProvider.prefsKey), 'dark');
  });
}
