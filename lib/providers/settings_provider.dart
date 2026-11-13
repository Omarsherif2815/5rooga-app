import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App settings. For now just the appearance: light, dark, or follow the
/// phone (the default). The choice is saved with SharedPreferences, so it
/// stays after a restart.
class SettingsProvider extends ChangeNotifier {
  SettingsProvider([this._themeMode = ThemeMode.system]);

  /// Where the theme is saved: `system`, `light` or `dark`.
  static const prefsKey = 'themeMode';

  ThemeMode _themeMode;

  ThemeMode get themeMode => _themeMode;

  /// Reads the saved theme (called once in `main()`, before the first
  /// frame). A missing or unknown value keeps the current one. Never throws.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final name = prefs.getString(prefsKey);
      final saved = ThemeMode.values.where((m) => m.name == name).firstOrNull;
      if (saved == null || saved == _themeMode) return;
      _themeMode = saved;
      notifyListeners();
    } on Exception {
      // No storage (e.g. in widget tests): keep the default.
    }
  }

  void setThemeMode(ThemeMode mode) {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    unawaited(_save(mode));
  }

  /// Switches to the opposite of what is on screen right now.
  void toggle(Brightness current) {
    setThemeMode(current == Brightness.dark ? ThemeMode.light : ThemeMode.dark);
  }

  /// Saves in the background; the screen has already changed.
  Future<void> _save(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, mode.name);
    } on Exception {
      // Not saved (no storage): it still applies until the app closes.
    }
  }
}
