import 'package:flutter/material.dart';

import '../logic/money.dart';
import '../theme/app_theme.dart';

/// One person's part of a [SplitBar].
class SplitBarSegment {
  const SplitBarSegment({
    required this.label,
    required this.amount,
    required this.colorIndex,
    this.avatarName,
  });

  /// Name read out by screen readers, e.g. "You". Its first letter is the
  /// slice's initial.
  final String label;
  final Money amount;

  /// Person colour index (You, Sara, Omar, Ali, Mariam, then extras).
  final int colorIndex;

  /// The person's real name, for the slice's initial when [label] is "You"
  /// (so it matches their avatar). Defaults to [label].
  final String? avatarName;
}

/// A 40 dp bar with one slice per payer, as wide as their share, labelled
/// with their initial and whole pounds ("A 908"). People who pay 0 are left
/// out.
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
      if (children.isNotEmpty) children.add(const SizedBox(width: 3));
      final pounds = segment.amount.piastres ~/ 100;
      children.add(
        Expanded(
          // Whole pounds keep the flex numbers small.
          flex: pounds > 0 ? pounds : 1,
          child: _Slice(segment: segment, pounds: pounds),
        ),
      );
    }

    return Semantics(
      label: label,
      container: true,
      child: ExcludeSemantics(
        child: SizedBox(
          height: 40,
          child: shown.isEmpty
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.matchDay.fill,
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

class _Slice extends StatelessWidget {
  const _Slice({required this.segment, required this.pounds});

  final SplitBarSegment segment;
  final int pounds;

  @override
  Widget build(BuildContext context) {
    final name = segment.avatarName ?? segment.label;
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: context.appColors.person(segment.colorIndex),
        borderRadius: BorderRadius.circular(6),
      ),
      // A thin slice drops the number first, then the initial.
      child: LayoutBuilder(
        builder: (context, constraints) {
          final style = context.amountStyle(15, color: MatchDayColors.ink);
          final avatar = Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .55),
              shape: BoxShape.circle,
            ),
            child: Text(initial, style: style.copyWith(fontSize: 12)),
          );
          if (constraints.maxWidth < 26) return const SizedBox.shrink();
          return Row(
            children: [
              avatar,
              if (constraints.maxWidth >= 64) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '$pounds',
                    style: style,
                    overflow: TextOverflow.clip,
                    softWrap: false,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
