import 'package:flutter/material.dart';

import '../../logic/split.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';

/// The teal "5rooga points" card: balance, what it is worth, and how far
/// to the next 10 EGP off. With [onTap] (Home and Profile) a tap opens
/// Rewards.
class PointsCard extends StatelessWidget {
  const PointsCard({super.key, required this.points, this.onTap});

  final int points;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.appColors.pointsCard,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(AppRadius.pointsCard),
      child: InkWell(
        onTap: onTap,
        child: Semantics(
          button: onTap != null,
          hint: onTap != null ? 'Opens your points history' : null,
          child: _content(context),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final app = context.appColors;
    const block = PointsRules.pointsPerBlock;
    final usable = (points ~/ block) * block;
    final discount = PointsRules.discountFor(usable);
    final towardsNext = points % block;
    final missing = block - towardsNext;
    final muted = context.text.bodyMedium?.copyWith(color: app.pointsCardMuted);

    return Stack(
      children: [
        // Decoration only: two rings in the top-right corner.
        Positioned(
          right: -56,
          top: -28,
          child: _Ring(size: 190, width: 22, color: app.onPointsCard),
        ),
        Positioned(
          right: 18,
          top: 18,
          child: _Ring(size: 54, width: 1.5, color: app.onPointsCard),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg + 2,
            AppSpacing.xl,
            AppSpacing.lg + 2,
            AppSpacing.lg + 2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '5rooga points'.toUpperCase(),
                style: context.text.labelSmall?.copyWith(
                  color: app.pointsCardMuted,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Semantics(
                    label: '$points points',
                    excludeSemantics: true,
                    child: Text(
                      '$points',
                      style: context.amountStyle(44, color: app.onPointsCard),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  if (usable > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: ShapeDecoration(
                        color: app.brassContainer,
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        '= ${discount.format()} off',
                        style: context.text.bodyLarge?.copyWith(
                          color: app.onBrassContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                label:
                    '$towardsNext of $block points towards the next '
                    '${PointsRules.blockValue.format()} off',
                excludeSemantics: true,
                child: LinearProgressIndicator(
                  value: towardsNext / block,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(4),
                  color: app.brassAccent,
                  backgroundColor: app.onPointsCard.withValues(alpha: 0.2),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$missing more for another '
                      '${PointsRules.blockValue.format()}',
                      style: muted,
                    ),
                  ),
                  Text('1 pt / ${PointsRules.earnPer.format()}', style: muted),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.size, required this.width, required this.color});

  final double size;
  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: color.withValues(alpha: 0.12),
            width: width,
          ),
        ),
      ),
    );
  }
}
