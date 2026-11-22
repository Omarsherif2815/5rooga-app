import 'package:flutter/material.dart';

import '../logic/dates.dart';
import '../models/models.dart';
import '../router.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import 'status_chip.dart';

/// One outing in a list (Home's Upcoming, the Outings tab): a date box,
/// the name, the place and time, and a status chip. Tapping it opens the
/// outing. [extra] is shown under the place (e.g. "Your share 780 EGP").
class OutingRow extends StatelessWidget {
  const OutingRow({super.key, required this.outing, this.extra});

  final Outing outing;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final date = outing.date;
    final chip = ChipStatus.forOuting(outing.status);
    final place = outing.venue == null
        ? 'Voting on ${outing.candidates.length} places'
        : outing.venueName;
    final extra = this.extra;

    return MergeSemantics(
      child: InkWell(
        onTap: () =>
            Navigator.pushNamed(context, Routes.outing, arguments: outing.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md + 2,
          ),
          child: Row(
            children: [
              _SmallDateBox(date: date),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      outing.name,
                      style: context.text.bodyLarge?.copyWith(fontSize: 16),
                    ),
                    Text(
                      date == null ? place : '$place · ${Dates.time(date)}',
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    ?extra,
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              StatusChip(chip),
            ],
          ),
        ),
      ),
    );
  }
}

/// The navy date box: "THU" over "12" in amber, or "TBD" when the date is
/// not set yet.
class _SmallDateBox extends StatelessWidget {
  const _SmallDateBox({required this.date});

  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final date = this.date;
    final top = context
        .amountStyle(11, weight: FontWeight.w600, color: md.scoreboardMuted)
        .copyWith(letterSpacing: 1.1);

    return Semantics(
      label: date == null ? 'Date to be decided' : Dates.short(date),
      excludeSemantics: true,
      child: Container(
        width: 48,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        decoration: BoxDecoration(
          color: md.scoreboard,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              date == null ? 'DATE' : Dates.weekdayShort(date).toUpperCase(),
              style: top,
            ),
            Text(
              date == null ? 'TBD' : '${date.day}',
              style: context
                  .amountStyle(20, color: md.amber)
                  .copyWith(height: 1.1),
            ),
          ],
        ),
      ),
    );
  }
}
