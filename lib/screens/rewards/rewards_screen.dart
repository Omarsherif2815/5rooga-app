import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../models/models.dart';
import '../../providers/user_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../home/points_card.dart';

/// Rewards: the points balance and the history of points earned and used.
/// Opened by tapping the points card on Home or Profile.
class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key});

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  @override
  void initState() {
    super.initState();
    // Live: read the latest history (demo keeps the fake one).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<UserProvider>().loadHistory();
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Rewards')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          PointsCard(points: user.points),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Earn 1 point for every 10 EGP you pay online. Every 100 points '
            'take 10 EGP off a bill.',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: AppSpacing.xl),
          Text('History', style: context.text.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          _history(context, user),
        ],
      ),
    );
  }

  Widget _history(BuildContext context, UserProvider user) {
    if (user.historyLoading && user.history.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (user.historyError != null) {
      return Row(
        children: [
          Expanded(
            child: Text(
              "Couldn't load your points history. Check your connection.",
              style: context.text.bodyMedium,
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(
                AppSizes.minTouchTarget,
                AppSizes.minTouchTarget,
              ),
            ),
            onPressed: user.loadHistory,
            child: const Text('Retry'),
          ),
        ],
      );
    }
    if (user.history.isEmpty) {
      return Text(
        'No points yet. Pay your share online to start earning.',
        style: context.text.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      );
    }
    return Card(
      child: Column(
        children: [
          for (final entry in user.history) _HistoryTile(entry: entry),
        ],
      ),
    );
  }
}

/// One history row: what it was for, "Earned" or "Used" with the date, and
/// the points ("+76" or "−200") in Plex Mono.
class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.entry});

  final PointsEntry entry;

  @override
  Widget build(BuildContext context) {
    final earned = entry.isEarned;
    final amount = earned ? '+${entry.points}' : '−${-entry.points}';
    final kind = earned ? 'Earned' : 'Used';
    final date = '${entry.at.day} ${Dates.monthShort(entry.at)}';

    return MergeSemantics(
      child: ListTile(
        minTileHeight: AppSizes.listRowHeight,
        title: Text(entry.label.isEmpty ? '5rooga points' : entry.label),
        subtitle: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '$kind · '),
              TextSpan(
                text: date,
                style: context.amountStyle(
                  13,
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        trailing: Semantics(
          label: '$kind ${entry.points.abs()} points',
          excludeSemantics: true,
          child: Text(
            '$amount pts',
            style: context.amountStyle(
              16,
              color: earned
                  ? context.appColors.success
                  : context.colors.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}
