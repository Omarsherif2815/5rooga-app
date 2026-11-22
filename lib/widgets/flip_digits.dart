import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Tile sizes of [FlipDigits]: width, height and font size of one tile.
enum FlipSize {
  s(20, 30, 22, 18),
  m(26, 38, 28, 24),
  l(36, 52, 40, 30);

  const FlipSize(this.width, this.height, this.fontSize, this.plainSize);

  final double width;
  final double height;
  final double fontSize;

  /// Size of the characters drawn without a tile (",", ":", ".").
  final double plainSize;
}

/// The flip-board digits, the design's second signature: one dark tile per
/// character with a split line across the middle and amber text, like an
/// airport or stadium board. Use at most one per screen.
///
/// Letters and digits get a tile; punctuation and spaces are drawn plain.
class FlipDigits extends StatelessWidget {
  const FlipDigits(
    this.text, {
    super.key,
    this.size = FlipSize.m,
    this.unit,
    this.light = false,
    this.semanticsLabel,
  });

  /// What to show, e.g. "2,333" or "8:41".
  final String text;
  final FlipSize size;

  /// Small label after the tiles, e.g. "EGP" or "PTS".
  final String? unit;

  /// Light text instead of amber (for runner-up rows on a scoreboard).
  final bool light;

  /// What screen readers say; defaults to the text and the unit.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final digitColor = light ? md.onScoreboard : md.amber;
    final unit = this.unit;

    final children = <Widget>[];
    for (final char in text.characters) {
      if (children.isNotEmpty) children.add(const SizedBox(width: 3));
      final tiled = RegExp(r'[0-9A-Za-z]').hasMatch(char);
      children.add(
        tiled
            ? _Tile(
                char: char,
                size: size,
                color: digitColor,
                tile: md.flipTile,
              )
            : Text(
                char,
                style: context.amountStyle(
                  size.plainSize,
                  color: md.scoreboardMuted,
                ),
              ),
      );
    }
    if (unit != null) {
      children.add(
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4),
          child: Text(
            unit.toUpperCase(),
            style: context
                .amountStyle(
                  15,
                  color: md.scoreboardMuted,
                  weight: FontWeight.w600,
                )
                .copyWith(letterSpacing: 15 * .08),
          ),
        ),
      );
    }

    return Semantics(
      label: semanticsLabel ?? [text, ?unit].join(' '),
      container: true,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: children,
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.char,
    required this.size,
    required this.color,
    required this.tile,
  });

  final String char;
  final FlipSize size;
  final Color color;
  final Color tile;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size.width,
      height: size.height,
      decoration: BoxDecoration(
        color: tile,
        borderRadius: BorderRadius.circular(5),
        // The tile's lower edge, slightly darker.
        border: Border(
          bottom: BorderSide(
            color: Colors.black.withValues(alpha: .25),
            width: 2,
          ),
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text(
            char,
            style: context
                .amountStyle(size.fontSize, color: color)
                .copyWith(height: 1),
          ),
          // The split line at 50%.
          Positioned(
            left: 0,
            right: 0,
            top: size.height / 2 - 1.75,
            child: Container(
              height: 1.5,
              color: Colors.black.withValues(alpha: .55),
            ),
          ),
        ],
      ),
    );
  }
}
