import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Light / Dark / System choice on Profile (light by default),
/// remembered in SharedPreferences under [prefsKey].
class ThemeModeProvider extends ChangeNotifier {
  ThemeModeProvider([this._mode = ThemeMode.light]);

  static const prefsKey = 'themeMode';

  ThemeMode _mode;

  /// True once the user picked a mode, so a slow [load] can't undo it.
  var _picked = false;
  var _disposed = false;

  ThemeMode get mode => _mode;

  /// Reads the saved choice. Without one (or without SharedPreferences, as
  /// in most widget tests) it stays light.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(prefsKey);
      for (final mode in ThemeMode.values) {
        if (mode.name == saved && !_picked && !_disposed && mode != _mode) {
          _mode = mode;
          notifyListeners();
        }
      }
    } on Object {
      // Nothing saved can be read: keep the default.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Switches to [mode] and saves it for next time.
  Future<void> setMode(ThemeMode mode) async {
    _picked = true;
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, mode.name);
    } on Object {
      // Not saved; it still applies until the app closes.
    }
  }
}
