import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The navy "scoreboard" panel, the design's first signature: a header strip
/// (label on the start side, amber value on the end side) above rows.
///
/// Rows are usually [ScoreboardRow]s, but any widget works (for example a
/// "Your turn" row with a button). Text and icons inside default to the
/// scoreboard's light colours.
class ScoreboardPanel extends StatelessWidget {
  const ScoreboardPanel({
    super.key,
    this.label,
    this.value,
    this.children = const [],
  });

  /// Header text on the start side, e.g. "Padel doubles · vote".
  final String? label;

  /// Header value on the end side in amber, e.g. "4 of 4 in".
  final String? value;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final headerStyle = context
        .overline(color: md.scoreboardMuted)
        .copyWith(fontSize: 13);
    final label = this.label;
    final value = this.value;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: md.scoreboard,
        borderRadius: BorderRadius.circular(18),
      ),
      child: IconTheme.merge(
        data: IconThemeData(color: md.onScoreboard),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: md.onScoreboard),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (label != null || value != null)
                Container(
                  color: Colors.white.withValues(alpha: .05),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          (label ?? '').toUpperCase(),
                          semanticsLabel: label,
                          style: headerStyle,
                        ),
                      ),
                      if (value != null)
                        Text(
                          value.toUpperCase(),
                          semanticsLabel: value,
                          style: headerStyle.copyWith(color: md.amber),
                        ),
                    ],
                  ),
                ),
              for (var i = 0; i < children.length; i++)
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: label == null && value == null && i == 0
                        ? null
                        : Border(
                            top: BorderSide(
                              color: md.onScoreboard.withValues(alpha: .1),
                            ),
                          ),
                  ),
                  child: children[i],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One row of a [ScoreboardPanel]: a condensed capitals name, with optional
/// widgets before and after it. The [lead] row (the winner, the biggest
/// share...) is tinted amber.
class ScoreboardRow extends StatelessWidget {
  const ScoreboardRow({
    super.key,
    required this.name,
    this.leading,
    this.trailing,
    this.lead = false,
    this.onTap,
  });

  final String name;
  final Widget? leading;
  final Widget? trailing;
  final bool lead;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final leading = this.leading;
    final trailing = this.trailing;
    final row = Container(
      color: lead ? md.amber.withValues(alpha: .12) : null,
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          if (leading != null) ...[leading, const SizedBox(width: 10)],
          Expanded(
            child: Text(
              name.toUpperCase(),
              semanticsLabel: name,
              style: context
                  .amountStyle(20, color: lead ? md.amber : md.onScoreboard)
                  .copyWith(height: 1.05),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 10), trailing],
        ],
      ),
    );
    final onTap = this.onTap;
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}
