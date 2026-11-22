import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../logic/points.dart';
import '../../models/models.dart';
import '../../providers/user_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/flip_digits.dart';
import '../../widgets/scoreboard_panel.dart';

/// Rewards, "season points" (screen 23): the balance on a scoreboard with
/// the way to the next 10 EGP, the three rules, and the history of points
/// earned and used. Opened from Home's points card or Profile.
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
    const gap = SizedBox(height: AppSpacing.md);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'REWARDS',
          semanticsLabel: 'Rewards',
          style: context.text.headlineMedium,
        ),
      ),
      body: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(
          20,
          AppSpacing.xs,
          20,
          AppSpacing.xl,
        ),
        children: [
          _Balance(points: user.points),
          gap,
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Rule(big: '1 PT', text: 'per 10 EGP paid by card'),
              SizedBox(width: AppSpacing.sm),
              _Rule(big: '100 PTS', text: '= 10 EGP off'),
              SizedBox(width: AppSpacing.sm),
              _Rule(big: 'ANY BILL', text: 'use them when you pay'),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Semantics(
            header: true,
            child: Text(
              'HISTORY',
              semanticsLabel: 'History',
              style: context.overline(),
            ),
          ),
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
        style: context.text.bodyMedium?.copyWith(color: context.matchDay.muted),
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          children: [
            for (var i = 0; i < user.history.length; i++) ...[
              if (i > 0) const Divider(),
              _HistoryRow(entry: user.history[i]),
            ],
          ],
        ),
      ),
    );
  }
}

/// The scoreboard: "SEASON POINTS", what is ready to use, the balance in
/// flip digits and a meter to the next 100 points.
class _Balance extends StatelessWidget {
  const _Balance({required this.points});

  final int points;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final off = PointsRules.discountFor(points);
    final block = PointsRules.pointsPerBlock;
    final toNext = block - points % block;
    return ScoreboardPanel(
      label: 'Season points',
      value: off.isPositive ? '${off.format()} off ready' : null,
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FlipDigits(
                '$points',
                size: FlipSize.l,
                unit: 'PTS',
                semanticsLabel: '$points points',
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: (points % block) / block,
                  minHeight: 8,
                  color: md.amber,
                  backgroundColor: md.onScoreboard.withValues(alpha: .12),
                  semanticsLabel: 'Progress to the next 10 EGP',
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '$toNext more points for the next 10 EGP',
                style: context.text.bodySmall?.copyWith(
                  color: md.scoreboardMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One of the three rule cards, e.g. "100 PTS = 10 EGP off".
class _Rule extends StatelessWidget {
  const _Rule({required this.big, required this.text});

  final String big;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  big,
                  semanticsLabel: big.toLowerCase(),
                  style: context.amountStyle(
                    20,
                    color: context.matchDay.amberText,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  text,
                  style: context.text.bodySmall?.copyWith(
                    color: context.matchDay.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One history row: the date, what it was for, "Earned" or "Used" in
/// words, and the points ("+76" in amber or "−200").
class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry});

  final PointsEntry entry;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final earned = entry.isEarned;
    final amount = earned ? '+${entry.points}' : '−${-entry.points}';
    final kind = earned ? 'Earned' : 'Used';
    final day = entry.at.day.toString().padLeft(2, '0');
    final date = '$day ${Dates.monthShort(entry.at)}';
    final detail = earned
        ? 'Earned · paid by card'
        : 'Used · ${PointsRules.discountFor(-entry.points).format()} off';

    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(
          children: [
            SizedBox(
              width: 54,
              child: Text(
                date.toUpperCase(),
                semanticsLabel: date,
                style: context.amountStyle(14, color: md.muted),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.label.isEmpty ? '5rooga points' : entry.label,
                      style: context.text.bodyLarge,
                    ),
                    Text(
                      detail,
                      style: context.text.bodySmall?.copyWith(color: md.muted),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Semantics(
              label: '$kind ${entry.points.abs()} points',
              excludeSemantics: true,
              child: Text(
                amount,
                style: context.amountStyle(
                  18,
                  color: earned ? md.amberText : context.colors.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
