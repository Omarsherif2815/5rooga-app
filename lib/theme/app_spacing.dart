/// Spacing scale of the "Ledger" design: 4, 8, 12, 16, 24.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;

  /// Left and right padding of every screen.
  static const double screen = 16;

  /// Gap between cards in a list.
  static const double cardGap = 12;
}

/// Corner radii of the "Ledger" design.
abstract final class AppRadius {
  /// Status chips, small boxes.
  static const double small = 8;

  /// SegmentedButton, inputs, small buttons.
  static const double control = 12;

  /// The main FilledButton.
  static const double button = 14;

  static const double card = 16;
  static const double pointsCard = 20;

  /// Top corners of the bottom payment panel.
  static const double sheet = 24;
}

/// Fixed sizes used by several widgets.
abstract final class AppSizes {
  static const double minTouchTarget = 48;
  static const double buttonHeight = 52;
  static const double payButtonHeight = 56;
  static const double listRowHeight = 56;
}
