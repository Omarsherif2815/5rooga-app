import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../logic/split.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../providers/todos.dart';
import '../../providers/user_provider.dart';
import '../../router.dart';
import '../../theme/app_theme.dart';
import '../../widgets/avatar_stack.dart';
import '../../widgets/flip_digits.dart';
import '../../widgets/match_timeline.dart';
import '../../widgets/notifications_bell.dart';
import '../../widgets/outing_row.dart';
import '../../widgets/scoreboard_panel.dart';
import '../../widgets/stadium_ticket.dart';
import '../../widgets/state_message.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/user_load_error.dart';

/// Home: the date and greeting, the next outing as a scoreboard ("Next
/// fixture", with a flip-board countdown and the outing's steps), the
/// points, invites as stadium tickets, what needs you, and the rest of the
/// upcoming outings. The bell opens the Notifications screen; the amber
/// button starts a new outing.
///
/// A new member with no outings sees "Your season" with an empty table
/// instead; while the list loads a skeleton scoreboard, and when it can't
/// load a red banner with Retry.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  /// Screen edge padding from the design.
  static const _edge = 20.0;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>();
    final outings = context.watch<OutingsProvider>();
    final invites = outings.invites;
    final upcoming = outings.upcoming;
    final listError = outings.listError;
    final now = context.read<Clock>().now();
    final loading = upcoming.isEmpty && outings.listLoading;
    final failed = upcoming.isEmpty && !loading && listError != null;
    final empty = upcoming.isEmpty && !loading && !failed;
    const gap = SizedBox(height: 12);

    return Scaffold(
      floatingActionButton: empty ? null : const _NewOutingButton(),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(
            _edge,
            14,
            _edge,
            // Room for the floating button.
            96,
          ),
          children: [
            _Header(
              overline: empty && invites.isEmpty
                  ? 'Welcome'
                  : '${Dates.short(now)} · ${greetingFor(now).toLowerCase()}',
              name: user.user.firstName,
            ),
            const SizedBox(height: 16),
            const UserLoadError(),
            if (loading) ...[
              const _LoadingFixture(),
              gap,
            ] else if (failed) ...[
              StateMessage(
                icon: Icons.wifi_off,
                title: listError,
                onRetry: outings.retryList,
              ),
              gap,
            ] else if (empty) ...[
              const _EmptySeason(),
              gap,
              const _FindFriendsCard(),
              gap,
            ] else ...[
              _NextFixture(outing: upcoming.first, now: now),
              gap,
            ],
            _PointsRow(
              points: user.points,
              onTap: () => Navigator.pushNamed(context, Routes.rewards),
            ),
            for (final invite in invites) ...[
              const SizedBox(height: 14),
              _InviteTicket(outing: invite),
            ],
            const _NeedsYou(),
            if (upcoming.length > 1) ...[
              const SizedBox(height: 20),
              Text('UPCOMING', style: context.overline()),
              const SizedBox(height: 8),
              _UpcomingGroup(outings: upcoming.skip(1).toList()),
            ],
          ],
        ),
      ),
    );
  }
}

/// "MON 9 NOV · GOOD EVENING" over the name in big condensed capitals, and
/// the bell.
class _Header extends StatelessWidget {
  const _Header({required this.overline, required this.name});

  final String overline;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(overline.toUpperCase(), style: context.overline()),
              const SizedBox(height: 2),
              Text(
                name.toUpperCase(),
                semanticsLabel: name,
                style: context.amountStyle(38).copyWith(height: 1),
              ),
            ],
          ),
        ),
        const NotificationsBell(),
      ],
    );
  }
}

/// The amber "New outing" button floating over the list.
class _NewOutingButton extends StatelessWidget {
  const _NewOutingButton();

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton.extended(
      heroTag: null,
      backgroundColor: context.matchDay.amber,
      foregroundColor: MatchDayColors.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onPressed: () => Navigator.pushNamed(context, Routes.newOuting),
      icon: const Icon(Icons.add),
      label: Text(
        'NEW OUTING',
        semanticsLabel: 'New outing',
        style: context.text.labelLarge?.copyWith(color: MatchDayColors.ink),
      ),
    );
  }
}

/// Which of the five steps (Vote · Order · Deposit · Booked · Bill) the
/// outing is on, and whether the booking step failed.
(int current, int? failed) _stepOf(OutingStatus status) => switch (status) {
  OutingStatus.vote => (0, null),
  OutingStatus.order => (1, null),
  OutingStatus.deposits => (2, null),
  OutingStatus.pendingVenue => (3, null),
  OutingStatus.rejected => (3, 3),
  OutingStatus.confirmed => (4, null),
  OutingStatus.billClosed => (4, null),
  OutingStatus.settled || OutingStatus.cancelled => (5, null),
};

/// The next outing as a scoreboard: where, "Your turn" when something
/// waits for you (otherwise its status), the name, the day and kick-off,
/// a countdown, who's going and the steps. Tapping it opens the outing.
class _NextFixture extends StatelessWidget {
  const _NextFixture({required this.outing, required this.now});

  final Outing outing;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final date = outing.date;
    final yourTurn = context.watch<OutingsProvider>().todos.any(
      (t) => t.outingId == outing.id && t.kind != TodoKind.invite,
    );
    final when = date != null
        ? '${Dates.short(date)} · kick-off ${Dates.time(date)}'
        : outing.venue == null
        ? 'Voting on ${outing.candidates.length} places'
        : 'Date to be decided';
    final left = date?.difference(now);
    final (current, failed) = _stepOf(outing.status);

    return Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () =>
              Navigator.pushNamed(context, Routes.outing, arguments: outing.id),
          child: ScoreboardPanel(
            label: outing.venue == null
                ? 'Next fixture'
                : 'Next fixture · ${outing.venueName}',
            value: yourTurn
                ? 'Your turn'
                : ChipStatus.forOuting(outing.status).label,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      outing.name.toUpperCase(),
                      semanticsLabel: outing.name,
                      style: context
                          .amountStyle(34, color: md.onScoreboard)
                          .copyWith(height: 1),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      when.toUpperCase(),
                      semanticsLabel: when,
                      style: context.amountStyle(
                        14,
                        color: md.scoreboardMuted,
                        weight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (left != null && left > Duration.zero)
                          _Countdown(left: left),
                        const Spacer(),
                        AvatarStack(
                          members: outing.goingMembers,
                          size: 30,
                          ring: md.scoreboard,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    MatchTimeline.at(
                      current,
                      failed: failed,
                      onScoreboard: true,
                    ),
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

/// "03 DAYS 02 HRS" on the flip board, read out as "3 days 2 hours to go".
class _Countdown extends StatelessWidget {
  const _Countdown({required this.left});

  final Duration left;

  @override
  Widget build(BuildContext context) {
    final days = left.inDays;
    final hours = left.inHours % 24;
    String two(int n) => n.toString().padLeft(2, '0');
    final label =
        '$days ${days == 1 ? 'day' : 'days'} '
        '$hours ${hours == 1 ? 'hour' : 'hours'} to go';
    return Semantics(
      label: label,
      container: true,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FlipDigits(two(days), unit: 'days'),
            const SizedBox(width: 10),
            FlipDigits(two(hours), unit: 'hrs'),
          ],
        ),
      ),
    );
  }
}

/// The scoreboard while the outings load: placeholder bars and dashes.
class _LoadingFixture extends StatelessWidget {
  const _LoadingFixture();

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    Widget bar(double widthFactor, double height) => FractionallySizedBox(
      widthFactor: widthFactor,
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: md.onScoreboard.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(6),
        ),
      ),
    );
    return Semantics(
      label: 'Loading your outings',
      container: true,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ScoreboardPanel(
              label: 'Next fixture',
              value: 'Loading…',
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 16,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      bar(.65, 28),
                      const SizedBox(height: 12),
                      bar(.45, 12),
                      const SizedBox(height: 12),
                      const FlipDigits('––'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              height: 64,
              decoration: BoxDecoration(
                color: md.fill,
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A new member's "Your season": an empty table waiting for friends, and
/// the amber button to plan the first outing.
class _EmptySeason extends StatelessWidget {
  const _EmptySeason();

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return ScoreboardPanel(
      label: 'Your season',
      value: '0 outings',
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _EmptyTable(),
              const SizedBox(height: 12),
              Text(
                'Plan your first outing',
                style: context.text.titleMedium?.copyWith(
                  color: md.onScoreboard,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Pick a time, invite friends by username, vote on the place. '
                'The bill splits itself at the end.',
                style: context.text.bodyMedium?.copyWith(
                  color: md.scoreboardMuted,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: md.amber,
                  foregroundColor: MatchDayColors.ink,
                ),
                onPressed: () => Navigator.pushNamed(context, Routes.newOuting),
                icon: const Icon(Icons.add, size: 20),
                label: const Text('New outing'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The empty table: four open seats around it and a caption.
class _EmptyTable extends StatelessWidget {
  const _EmptyTable();

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    Widget seat() => Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: md.scoreboardMuted, width: 2),
      ),
      child: Text(
        '+',
        style: context.amountStyle(16, color: md.scoreboardMuted),
      ),
    );
    Widget seats() => Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [seat(), const SizedBox(width: 50), seat()],
    );
    return Semantics(
      label: 'Empty table, invite your friends',
      container: true,
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: md.onScoreboard.withValues(alpha: .05),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              seats(),
              const SizedBox(height: 6),
              Container(
                width: 170,
                height: 40,
                decoration: BoxDecoration(
                  color: md.onScoreboard.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 6),
              seats(),
              const SizedBox(height: 8),
              Text(
                'EMPTY TABLE · INVITE YOUR FRIENDS',
                style: context.overline(color: md.scoreboardMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The navy icon tile of the design (`oi`): an amber icon on navy.
class _IconTile extends StatelessWidget {
  const _IconTile(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: md.scoreboard,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: md.amber),
    );
  }
}

/// A card with the design's thin border and 16 radius; tappable when
/// [onTap] is set.
class _Card extends StatelessWidget {
  const _Card({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Material(
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// "Find your friends" for a new member: opens Friends.
class _FindFriendsCard extends StatelessWidget {
  const _FindFriendsCard();

  @override
  Widget build(BuildContext context) {
    return _Card(
      onTap: () => Navigator.pushNamed(context, Routes.friends),
      child: Row(
        children: [
          const _IconTile(Icons.person_add_outlined),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Find your friends', style: context.text.bodyLarge),
                Text(
                  'Search by name or @username',
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: context.colors.onSurfaceVariant),
        ],
      ),
    );
  }
}

/// The points in one row: "240 PTS", what they are worth, and a meter to
/// the next 10 EGP off. A tap opens Rewards.
class _PointsRow extends StatelessWidget {
  const _PointsRow({required this.points, required this.onTap});

  final int points;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    const block = PointsRules.pointsPerBlock;
    final usable = (points ~/ block) * block;
    final towardsNext = points % block;
    final small = context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    final pts = context.amountStyle(16, color: md.amberText);

    return Semantics(
      hint: 'Opens your points history',
      child: _Card(
        onTap: onTap,
        padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 14, 10),
        child: Row(
          children: [
            const _IconTile(Icons.military_tech_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: points == 0
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('0 PTS', semanticsLabel: '0 points', style: pts),
                        Text(
                          'Pay by card: 1 pt per '
                          '${PointsRules.earnPer.format()}. $block pts = '
                          '${PointsRules.blockValue.format()} off.',
                          style: small,
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '$points PTS',
                                semanticsLabel: '$points points',
                                style: pts,
                              ),
                            ),
                            Text(
                              usable > 0
                                  ? '${PointsRules.discountFor(usable).format()}'
                                        ' off ready'
                                  : '${block - towardsNext} more for '
                                        '${PointsRules.blockValue.format()} off',
                              style: small,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Semantics(
                          label:
                              '$towardsNext of $block points to the next '
                              '${PointsRules.blockValue.format()}',
                          excludeSemantics: true,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: towardsNext / block,
                              minHeight: 8,
                              color: md.amber,
                              backgroundColor: md.fill,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An invite as a stadium ticket (who invited you, the place, kick-off and
/// how many are going, the day on the stub) with Decline and Join under
/// it. Tapping the ticket opens the outing so you can look before joining.
class _InviteTicket extends StatelessWidget {
  const _InviteTicket({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final date = outing.date;
    final from = outing.member(outing.organizerId).name;
    final actions = context.read<OutingsProvider>();

    void say(String message, VoidCallback undo) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            action: SnackBarAction(label: 'Undo', onPressed: undo),
          ),
        );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StadiumTicket(
          stripStart: 'Invite · $from',
          title: outing.name,
          fields: [
            TicketField('Place', outing.venueName),
            TicketField('Kick-off', date == null ? 'TBD' : Dates.time(date)),
            TicketField('Admit', '${outing.goingMembers.length}'),
          ],
          stubLabel: date == null ? 'Date' : Dates.weekdayShort(date),
          stubValue: date == null ? 'TBD' : '${date.day}',
          onTap: () =>
              Navigator.pushNamed(context, Routes.outing, arguments: outing.id),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  backgroundColor: context.colors.surfaceContainerLowest,
                  foregroundColor: context.colors.onSurface,
                ),
                onPressed: () {
                  actions.decline(outing.id);
                  say(
                    'You turned down ${outing.name}.',
                    () => actions.undecline(outing.id),
                  );
                },
                child: Text(
                  'Decline',
                  semanticsLabel: 'Decline ${outing.name}',
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () {
                  actions.join(outing.id);
                  say(
                    'You joined ${outing.name}.',
                    () => actions.unjoin(outing.id),
                  );
                },
                child: Text('Join', semanticsLabel: 'Join ${outing.name}'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The rest of the upcoming outings, one row each, in a bordered group.
class _UpcomingGroup extends StatelessWidget {
  const _UpcomingGroup({required this.outings});

  final List<Outing> outings;

  @override
  Widget build(BuildContext context) {
    return _Card(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < outings.length; i++) ...[
            if (i > 0) const Divider(),
            OutingRow(outing: outings[i]),
          ],
        ],
      ),
    );
  }
}

/// "Needs you": everything waiting for the user across their outings (a
/// vote, an order, a deposit...). Invites are left out: they have their own
/// tickets with a Join button. Hidden when nothing is waiting.
class _NeedsYou extends StatelessWidget {
  const _NeedsYou();

  @override
  Widget build(BuildContext context) {
    final todos = [
      for (final t in context.watch<OutingsProvider>().todos)
        if (t.kind != TodoKind.invite) t,
    ];
    if (todos.isEmpty) return const SizedBox.shrink();
    final scheme = context.colors;

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('NEEDS YOU', style: context.overline()),
          const SizedBox(height: 8),
          _Card(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < todos.length; i++) ...[
                  if (i > 0) const Divider(indent: 16, endIndent: 16),
                  InkWell(
                    onTap: () => Navigator.pushNamed(
                      context,
                      Routes.outing,
                      arguments: todos[i].outingId,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 58),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: scheme.primaryContainer,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                _iconFor(todos[i].kind),
                                size: 20,
                                color: scheme.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    todos[i].title,
                                    style: context.text.bodyLarge?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  Text(
                                    todos[i].subtitle,
                                    style: context.text.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static IconData _iconFor(TodoKind kind) => switch (kind) {
    TodoKind.invite => Icons.mail_outline,
    TodoKind.vote => Icons.how_to_vote_outlined,
    TodoKind.pickPlace => Icons.place_outlined,
    TodoKind.order => Icons.restaurant_menu,
    TodoKind.closeOrders => Icons.playlist_add_check,
    TodoKind.deposit => Icons.payments_outlined,
    TodoKind.booking => Icons.event_available,
    TodoKind.askAgain => Icons.event_busy,
  };
}
