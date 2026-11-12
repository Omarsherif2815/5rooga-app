import 'package:flutter/material.dart';

import '../logic/money.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';

/// One person's part of a [SplitBar].
class SplitBarSegment {
  const SplitBarSegment({
    required this.label,
    required this.amount,
    required this.colorIndex,
  });

  /// Name read out by screen readers, e.g. "You".
  final String label;
  final Money amount;

  /// Person colour index (repeats after 3).
  final int colorIndex;
}

/// A 12 dp bar with one rounded segment per person, as wide as their share.
/// People who pay 0 are left out.
class SplitBar extends StatelessWidget {
  const SplitBar({super.key, required this.segments});

  final List<SplitBarSegment> segments;

  @override
  Widget build(BuildContext context) {
    final shown = segments.where((s) => s.amount.isPositive).toList();
    final label = shown.isEmpty
        ? 'Nothing to split'
        : 'Split: ${shown.map((s) => '${s.label} ${s.amount.format()}').join(', ')}';

    final children = <Widget>[];
    for (final segment in shown) {
      if (children.isNotEmpty) {
        children.add(const SizedBox(width: AppSpacing.xs));
      }
      children.add(
        Expanded(
          // Whole pounds keep the flex numbers small.
          flex: segment.amount.piastres ~/ 100 > 0
              ? segment.amount.piastres ~/ 100
              : 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: context.appColors.person(segment.colorIndex),
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ),
      );
    }

    return Semantics(
      label: label,
      container: true,
      child: ExcludeSemantics(
        child: SizedBox(
          height: 12,
          child: shown.isEmpty
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.colors.surfaceContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
        ),
      ),
    );
  }
}
