import 'package:flutter/material.dart';

/// App settings. For now just the appearance: light, dark, or follow the
/// phone (the default). Saved with SharedPreferences in phase 1.
class SettingsProvider extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.system;

  ThemeMode get themeMode => _themeMode;

  void setThemeMode(ThemeMode mode) {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
  }

  /// Switches to the opposite of what is on screen right now.
  void toggle(Brightness current) {
    setThemeMode(current == Brightness.dark ? ThemeMode.light : ThemeMode.dark);
  }
}
