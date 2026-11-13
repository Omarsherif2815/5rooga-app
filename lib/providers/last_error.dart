import 'package:flutter/foundation.dart';

/// A provider whose background saves can fail.
///
/// Its methods change what is shown at once and write to the database in
/// the background. When a write fails it sets [lastError] (e.g. "Couldn't
/// save the menu. Check your connection."), and `ErrorSnackListener` shows
/// it once as a SnackBar and clears it.
mixin LastError on ChangeNotifier {
  String? _lastError;

  /// The newest failed save, not shown yet; null when there is none.
  String? get lastError => _lastError;

  /// Marks [lastError] as shown. No notify: nothing on screen depends on it.
  void clearLastError() => _lastError = null;

  /// Sets [lastError] and tells the listeners.
  @protected
  void reportError(String message) {
    _lastError = message;
    notifyListeners();
  }
}
