import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// One line of a [Receipt]: a label, dotted leaders, and the amount.
class ReceiptLine {
  const ReceiptLine(this.label, this.amount, {this.strong = false});

  final String label;

  /// Already formatted, e.g. "2,140 EGP" or "−400 EGP".
  final String amount;

  /// A bold total line.
  final bool strong;
}

/// A printed receipt: paper card (it stays light in dark mode), lines with
/// dotted leaders, anything else below them (e.g. a SplitBar), and a torn
/// bottom edge.
class Receipt extends StatelessWidget {
  const Receipt({super.key, required this.lines, this.children = const []});

  final List<ReceiptLine> lines;

  /// Shown under the lines, e.g. a [SplitBar] or a "Left to pay" total.
  final List<Widget> children;

  /// Receipts always use dark ink, in both themes.
  static const ink = MatchDayColors.ink;
  static const _leader = Color(0xFFC9C3B8);

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
          decoration: BoxDecoration(
            color: md.paper,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: ink),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final line in lines) _Line(line: line),
                ...children,
              ],
            ),
          ),
        ),
        ClipPath(
          clipper: _TornEdge(),
          child: Container(height: 12, color: md.paper),
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.line});

  final ReceiptLine line;

  @override
  Widget build(BuildContext context) {
    final style = context
        .amountStyle(
          line.strong ? 18 : 16,
          color: Receipt.ink,
          weight: line.strong ? FontWeight.w700 : FontWeight.w500,
        )
        .copyWith(height: 1.5);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 1.5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(line.label, style: style),
            const Expanded(child: _Leaders()),
            Text(line.amount, style: style),
          ],
        ),
      ),
    );
  }
}

/// The dotted leaders between a label and its amount.
class _Leaders extends StatelessWidget {
  const _Leaders();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final count = (constraints.maxWidth / 4).floor().clamp(0, 400);
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(
              count,
              (_) => Container(
                width: 1.5,
                height: 1.5,
                decoration: const BoxDecoration(
                  color: Receipt._leader,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The torn bottom edge: half circles cut out every 16 dp along the bottom.
class _TornEdge extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final paper = Path()..addRect(Offset.zero & size);
    final holes = Path();
    for (var x = 8.0; x < size.width + 8; x += 16) {
      holes.addOval(Rect.fromCircle(center: Offset(x, size.height), radius: 6));
    }
    return Path.combine(PathOperation.difference, paper, holes);
  }

  @override
  bool shouldReclip(_TornEdge oldClipper) => false;
}
