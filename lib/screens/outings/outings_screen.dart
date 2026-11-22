import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../providers/payments_provider.dart';
import '../../router.dart';
import '../../theme/app_theme.dart';
import '../../widgets/avatar_stack.dart';
import '../../widgets/state_message.dart';
import '../../widgets/status_chip.dart';

/// The Outings tab: "Active" outings as fixture cards (date box, name,
/// status, place, who's going), then "Past results" (everyone paid, or
/// cancelled) with what you paid, so the tab doubles as a history. A
/// search filters both by outing or place name; the amber button plans a
/// new outing.
class OutingsScreen extends StatefulWidget {
  const OutingsScreen({super.key});

  @override
  State<OutingsScreen> createState() => _OutingsScreenState();
}

class _OutingsScreenState extends State<OutingsScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Outing o) {
    final query = _search.text.trim().toLowerCase();
    return query.isEmpty ||
        o.name.toLowerCase().contains(query) ||
        o.venueName.toLowerCase().contains(query);
  }

  @override
  Widget build(BuildContext context) {
    final outings = context.watch<OutingsProvider>();
    final upcoming = outings.upcoming;
    final past = outings.past;
    final active = upcoming.where(_matches).toList();
    final done = past.where(_matches).toList();
    final listError = outings.listError;
    final nothing = upcoming.isEmpty && past.isEmpty;
    final searching = _search.text.trim().isNotEmpty;
    final md = context.matchDay;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: 20,
        title: Text(
          'YOUR OUTINGS',
          semanticsLabel: 'Your outings',
          style: context.amountStyle(38).copyWith(height: 1),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'new-outing',
        backgroundColor: md.amber,
        foregroundColor: MatchDayColors.ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        onPressed: () => Navigator.pushNamed(context, Routes.newOuting),
        icon: const Icon(Icons.add),
        label: Text(
          'NEW OUTING',
          semanticsLabel: 'New outing',
          style: context
              .amountStyle(17, color: MatchDayColors.ink)
              .copyWith(letterSpacing: 1),
        ),
      ),
      body: ListView(
        // Room at the bottom so the button doesn't cover the last row.
        padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 96),
        children: [
          SearchBar(
            controller: _search,
            hintText: 'Search outings or places',
            leading: Icon(Icons.search, color: context.colors.onSurfaceVariant),
            elevation: const WidgetStatePropertyAll(0),
            constraints: const BoxConstraints(minHeight: 52),
            backgroundColor: WidgetStatePropertyAll(
              context.colors.surfaceContainerLowest,
            ),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            side: WidgetStatePropertyAll(
              BorderSide(color: context.colors.outline, width: 1.5),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          if (nothing && outings.listLoading)
            const LoadingMessage('Loading your outings')
          else if (nothing && listError != null)
            StateMessage(
              icon: Icons.cloud_off_outlined,
              title: listError,
              onRetry: outings.retryList,
            )
          else if (searching && active.isEmpty && done.isEmpty)
            _Empty('No outings match your search.')
          else ...[
            _Overline('Active · ${active.length}'),
            if (active.isEmpty)
              _Empty(
                searching
                    ? 'No active outings match your search.'
                    : 'No upcoming outings. Plan one from Home.',
              ),
            for (final outing in active) ...[
              _FixtureCard(outing: outing),
              const SizedBox(height: 10),
            ],
            if (done.isNotEmpty) ...[
              const SizedBox(height: 6),
              _Overline('Past results'),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: context.colors.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: context.colors.outlineVariant),
                ),
                child: Column(
                  children: [
                    for (final (i, outing) in done.indexed) ...[
                      if (i > 0) const Divider(),
                      _PastRow(outing: outing),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// A caps section label ("ACTIVE · 3").
class _Overline extends StatelessWidget {
  const _Overline(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 10),
      child: Semantics(
        header: true,
        child: Text(
          text.toUpperCase(),
          semanticsLabel: text,
          style: context.overline(),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        text,
        style: context.text.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// An active outing as a fixture: a navy date box (THU / 12 / 8 PM), the
/// name in caps with its status chip, the place and who organizes, and the
/// people going. Tapping it opens the outing.
class _FixtureCard extends StatelessWidget {
  const _FixtureCard({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final place = outing.venue == null
        ? 'Voting on ${outing.candidates.length} places'
        : outing.venueName;
    final who = outing.isOrganizer
        ? 'you organize'
        : outing.nameOf(outing.organizerId);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: colors.outlineVariant),
    );

    return Material(
      color: colors.surfaceContainerLowest,
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: () =>
            Navigator.pushNamed(context, Routes.outing, arguments: outing.id),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              _DateBox(date: outing.date),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            outing.name.toUpperCase(),
                            semanticsLabel: outing.name,
                            style: context
                                .amountStyle(20)
                                .copyWith(height: 1.05),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusChip(ChipStatus.forOuting(outing.status)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$place · $who',
                      style: context.text.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 4),
                    AvatarStack(members: outing.goingMembers, size: 30),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The navy date box: "THU", "12" in amber, "8 PM"; "TBD" without a date.
class _DateBox extends StatelessWidget {
  const _DateBox({required this.date});

  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final date = this.date;
    final small = context
        .amountStyle(11, weight: FontWeight.w600, color: md.scoreboardMuted)
        .copyWith(letterSpacing: 1.1);
    return Semantics(
      label: date == null
          ? 'Date to be decided'
          : '${Dates.short(date)}, ${Dates.time(date)}',
      excludeSemantics: true,
      child: Container(
        width: 56,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: md.scoreboard,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              date == null ? 'DATE' : Dates.weekdayShort(date).toUpperCase(),
              style: small,
            ),
            Text(
              date == null ? 'TBD' : '${date.day}',
              style: context
                  .amountStyle(24, color: md.amber)
                  .copyWith(height: 1),
            ),
            Text(
              date == null
                  ? ' '
                  : Dates.time(date).replaceAll(':00', '').toUpperCase(),
              style: small,
            ),
          ],
        ),
      ),
    );
  }
}

/// A past outing: "02 NOV", the name, the place (and your share once
/// settled), and its status chip.
class _PastRow extends StatelessWidget {
  const _PastRow({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final date = outing.date;
    final muted = context.colors.onSurfaceVariant;
    return MergeSemantics(
      child: InkWell(
        onTap: () =>
            Navigator.pushNamed(context, Routes.outing, arguments: outing.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 52,
                child: Text(
                  date == null
                      ? 'TBD'
                      : '${date.day.toString().padLeft(2, '0')} '
                            '${Dates.monthShort(date).toUpperCase()}',
                  semanticsLabel: date == null ? 'No date' : Dates.short(date),
                  style: context.amountStyle(15, color: muted),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      outing.name,
                      style: context.text.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      outing.venueName,
                      style: context.text.bodySmall?.copyWith(
                        color: muted,
                        fontSize: 12,
                      ),
                    ),
                    _YourShare(outing: outing),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              StatusChip(ChipStatus.forOuting(outing.status)),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Your share 780 EGP" under a settled outing: the bill's share after
/// deposits, before any points. Nothing for a cancelled one.
class _YourShare extends StatelessWidget {
  const _YourShare({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    if (outing.status != OutingStatus.settled) return const SizedBox.shrink();
    final share = context.read<PaymentsProvider>().myShare(outing.id);
    final muted = context.colors.onSurfaceVariant;
    return Row(
      children: [
        Text(
          'Your share ',
          style: context.text.bodySmall?.copyWith(color: muted, fontSize: 12),
        ),
        Text(
          share.format(),
          style: context.amountStyle(13, weight: FontWeight.w600, color: muted),
        ),
      ],
    );
  }
}
