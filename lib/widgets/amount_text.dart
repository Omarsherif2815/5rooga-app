import 'package:flutter/material.dart';

import '../logic/money.dart';
import '../theme/app_theme.dart';

/// Money written as "780 EGP" in Barlow Condensed with tabular figures.
class AmountText extends StatelessWidget {
  const AmountText(this.amount, {super.key, this.size = 15, this.color});

  final Money amount;
  final double size;

  /// Defaults to onSurface.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      amount.format(),
      style: context.amountStyle(size, color: color),
      maxLines: 1,
      softWrap: false,
    );
  }
}
