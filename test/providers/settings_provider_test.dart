import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/providers/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<String?> saved() async => (await SharedPreferences.getInstance())
      .getString(SettingsProvider.prefsKey);

  test('follows the phone when nothing is saved', () async {
    final settings = SettingsProvider();
    await settings.load();
    expect(settings.themeMode, ThemeMode.system);
  });

  test('loads the saved theme and tells the app', () async {
    SharedPreferences.setMockInitialValues({SettingsProvider.prefsKey: 'dark'});
    final settings = SettingsProvider();
    var notified = 0;
    settings.addListener(() => notified++);

    await settings.load();

    expect(settings.themeMode, ThemeMode.dark);
    expect(notified, 1);
  });

  test('an unknown saved value keeps the default', () async {
    SharedPreferences.setMockInitialValues({
      SettingsProvider.prefsKey: 'purple',
    });
    final settings = SettingsProvider();
    await settings.load();
    expect(settings.themeMode, ThemeMode.system);
  });

  test('a new choice is saved and survives a restart', () async {
    final settings = SettingsProvider();
    settings.setThemeMode(ThemeMode.light);
    await pumpEventQueue();
    expect(await saved(), 'light');

    settings.toggle(Brightness.light);
    await pumpEventQueue();
    expect(settings.themeMode, ThemeMode.dark);
    expect(await saved(), 'dark');

    final afterRestart = SettingsProvider();
    await afterRestart.load();
    expect(afterRestart.themeMode, ThemeMode.dark);
  });

  test('choosing the same theme again does nothing', () async {
    final settings = SettingsProvider(ThemeMode.dark);
    var notified = 0;
    settings.addListener(() => notified++);
    settings.setThemeMode(ThemeMode.dark);
    await pumpEventQueue();
    expect(notified, 0);
    expect(await saved(), isNull);
  });
}
