import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A Card cut like a ticket: a dashed line between two parts, with a
/// half-circle notch at each end of the line.
///
/// The notches are two 22 dp circles in the scaffold background colour,
/// laid over the card's edge in a Stack. No custom painting.
class TicketCard extends StatelessWidget {
  /// Cut across: [first] on top, [second] below.
  const TicketCard({super.key, required this.first, required this.second})
    : direction = Axis.vertical;

  /// Cut from top to bottom: [first] on the left, [second] on the right.
  /// Used for invites, with the Join button on the right.
  const TicketCard.sideways({
    super.key,
    required this.first,
    required this.second,
  }) : direction = Axis.horizontal;

  final Widget first;
  final Widget second;

  /// The direction the two parts are laid out in.
  final Axis direction;

  static const double notchSize = 22;

  @override
  Widget build(BuildContext context) {
    final isColumn = direction == Axis.vertical;
    final cut = _Cut(across: isColumn);

    final content = isColumn
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, cut, second],
          )
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: first),
                cut,
                second,
              ],
            ),
          );

    return Card(child: content);
  }
}

/// The dashed line plus its two notches.
class _Cut extends StatelessWidget {
  const _Cut({required this.across});

  /// True for a horizontal line (top/bottom parts).
  final bool across;

  @override
  Widget build(BuildContext context) {
    const size = TicketCard.notchSize;
    const half = size / 2;
    final notch = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: context.appColors.scaffoldBackground,
        shape: BoxShape.circle,
      ),
    );

    return SizedBox(
      width: across ? null : size,
      height: across ? size : null,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Padding(
              padding: across
                  ? const EdgeInsets.symmetric(horizontal: 18)
                  : const EdgeInsets.symmetric(vertical: 18),
              child: Center(child: _DashedLine(across: across)),
            ),
          ),
          if (across) ...[
            Positioned(left: -half, top: 0, child: notch),
            Positioned(right: -half, top: 0, child: notch),
          ] else ...[
            Positioned(top: -half, left: 0, child: notch),
            Positioned(bottom: -half, left: 0, child: notch),
          ],
        ],
      ),
    );
  }
}

/// A dashed line made of small boxes.
class _DashedLine extends StatelessWidget {
  const _DashedLine({required this.across});

  final bool across;

  static const double dash = 6;
  static const double gap = 4;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.outlineVariant;
    return LayoutBuilder(
      builder: (context, constraints) {
        final length = across ? constraints.maxWidth : constraints.maxHeight;
        final count = ((length + gap) / (dash + gap)).floor().clamp(0, 1000);
        final dashes = List.generate(
          count,
          (_) => SizedBox(
            width: across ? dash : 1,
            height: across ? 1 : dash,
            child: ColoredBox(color: color),
          ),
        );
        return Flex(
          direction: across ? Axis.horizontal : Axis.vertical,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          mainAxisSize: MainAxisSize.max,
          children: dashes,
        );
      },
    );
  }
}
