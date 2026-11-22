import 'package:flutter/material.dart';

/// A dashed line, horizontal or vertical, that fills the space it gets.
/// Used for the ticket's perforation and the live feed's row dividers.
class DashedLine extends StatelessWidget {
  const DashedLine({
    super.key,
    required this.color,
    this.vertical = false,
    this.thickness = 1,
    this.dash = 4,
    this.gap = 3,
  });

  final Color color;
  final bool vertical;
  final double thickness;
  final double dash;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final length = vertical ? constraints.maxHeight : constraints.maxWidth;
        if (!length.isFinite || length <= 0) return const SizedBox.shrink();
        final count = ((length + gap) / (dash + gap)).floor();
        final piece = SizedBox(
          width: vertical ? thickness : dash,
          height: vertical ? dash : thickness,
          child: ColoredBox(color: color),
        );
        final pieces = List.generate(count, (_) => piece);
        return vertical
            ? Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: pieces,
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: pieces,
              );
      },
    );
  }
}
