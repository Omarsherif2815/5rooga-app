import 'package:flutter/material.dart';

import '../../logic/split.dart';
import '../../theme/app_theme.dart';
import '../../widgets/scoreboard_panel.dart';

/// The "Season points" scoreboard: the balance in big amber figures, what
/// it is worth ("20 EGP off ready") and a meter to the next 10 EGP off.
/// With [onTap] (Profile) a tap opens Rewards.
class PointsCard extends StatelessWidget {
  const PointsCard({super.key, required this.points, this.onTap});

  final int points;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    const block = PointsRules.pointsPerBlock;
    final usable = (points ~/ block) * block;
    final towardsNext = points % block;
    final missing = block - towardsNext;
    final next = PointsRules.blockValue.format();

    final panel = ScoreboardPanel(
      label: 'Season points',
      value: usable > 0
          ? '${PointsRules.discountFor(usable).format()} off ready'
          : null,
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                label: '$points points',
                excludeSemantics: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '$points',
                      style: context
                          .amountStyle(52, color: md.amber)
                          .copyWith(height: .95),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'PTS',
                      style: context.amountStyle(20, color: md.scoreboardMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Semantics(
                label: '$towardsNext of $block points to the next $next off',
                excludeSemantics: true,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: towardsNext / block,
                    minHeight: 8,
                    color: md.amber,
                    backgroundColor: md.onScoreboard.withValues(alpha: .12),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '$missing more points for the next $next',
                style: context.text.bodySmall?.copyWith(
                  color: md.scoreboardMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final onTap = this.onTap;
    if (onTap == null) return panel;
    return Semantics(
      button: true,
      hint: 'Opens your points history',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: panel,
        ),
      ),
    );
  }
}
