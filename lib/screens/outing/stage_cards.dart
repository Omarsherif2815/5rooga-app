import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/money.dart';
import '../../logic/dates.dart';
import '../../logic/split.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../providers/venues_provider.dart';
import '../../router.dart';
import '../../theme/app_theme.dart';
import '../../widgets/avatar_stack.dart';
import '../../widgets/flip_digits.dart';
import '../../widgets/live_feed.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/scoreboard_panel.dart';
import '../../widgets/stadium_ticket.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/venue_scene.dart';

// The parts of the outing page, one per step. Each step's FlipDigits (the
// leading vote, your deposit, dishes served) never shows next to another
// one: the steps don't overlap.

/// A condensed capitals text with the normal case for screen readers.
Text _caps(String text, TextStyle style, {TextAlign? align}) => Text(
  text.toUpperCase(),
  semanticsLabel: text,
  textAlign: align,
  style: style,
);

/// A section heading: condensed capitals, e.g. "WHERE TO?".
class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: _caps(text, context.amountStyle(24).copyWith(height: 1)),
    );
  }
}

/// The venue's kind as the scene that draws it.
SceneKind sceneKindOf(VenueKind kind) => switch (kind) {
  VenueKind.cafe => SceneKind.cafe,
  VenueKind.restaurant => SceneKind.restaurant,
  VenueKind.padel => SceneKind.padel,
  VenueKind.bowling => SceneKind.bowling,
  VenueKind.escapeRoom => SceneKind.escapeRoom,
};

bool _isBirthday(Outing outing, String id) =>
    outing.exceptionReasons[id]?.toLowerCase().contains('birthday') ?? false;

bool _paid(PaymentStatus s) =>
    s == PaymentStatus.paidOnline ||
    s == PaymentStatus.paidCash ||
    s == PaymentStatus.paidInstapay;

/// True once the bill is closed and [id]'s share is 0 or below (their deposit
/// covered it, so there is nothing to pay; below 0 the venue gives money back).
bool _nothingToPay(Outing outing, String id) {
  final share = outing.closedBill?.shares[id];
  return share != null && !share.toPay.isPositive;
}

/// The badge on someone's seat, from the real state of the current step:
/// ordered, deposit paid, bill paid (or nothing to pay). A birthday always
/// shows the cake.
SeatBadge? _seatBadge(Outing outing, String id) {
  if (_isBirthday(outing, id)) return SeatBadge.birthday;
  return switch (outing.stage) {
    OutingStage.order =>
      outing.hasConfirmedOrder(id) ? SeatBadge.done : SeatBadge.waiting,
    OutingStage.deposits =>
      outing.hasPaidDeposit(id) ? SeatBadge.done : SeatBadge.waiting,
    OutingStage.bill =>
      _paid(outing.statusOf(id)) || _nothingToPay(outing, id)
          ? SeatBadge.done
          : SeatBadge.waiting,
    OutingStage.vote || OutingStage.request || OutingStage.booked => null,
  };
}

// --------------------------------------------------------------- Scene ----

/// Who's going, drawn as the venue (a café table, a padel court...), with
/// each seat's badge and the step's progress written under it.
class OutingScene extends StatelessWidget {
  const OutingScene({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final going = outing.goingMembers;
    if (going.isEmpty) return const SizedBox.shrink();
    final venue = outing.likelyVenue;
    final total = going.length;
    final (int? done, String? progress) = switch (outing.stage) {
      OutingStage.order => (
        outing.ordersConfirmedCount,
        '${outing.ordersConfirmedCount} of $total ordered',
      ),
      OutingStage.deposits => (
        outing.depositsPaidCount,
        '${outing.depositsPaidCount} of $total '
            '${outing.paysInFull ? 'paid' : 'deposits paid'}',
      ),
      OutingStage.bill => (
        going.where((m) => _paid(outing.statusOf(m.id))).length,
        null,
      ),
      _ => (null, null),
    };
    final table = outing.tableLabel;
    final birthdays = going.where((m) => _isBirthday(outing, m.id)).toList();
    final foot = context
        .overline(color: context.matchDay.muted)
        .copyWith(fontSize: 13, letterSpacing: 13 * .06);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VenueScene(
          kind: sceneKindOf(venue.kind),
          caption: [venue.kind.label, ?table].join(' · '),
          centerLabel: done == null ? null : '$done / $total',
          seats: [
            for (final m in going)
              SceneSeat(
                name: outing.displayName(m.id),
                colorIndex: m.colorIndex,
                badge: _seatBadge(outing, m.id),
                isHead: _isBirthday(outing, m.id),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _caps(
                progress ?? '$total ${total == 1 ? 'person' : 'people'} going',
                foot,
              ),
            ),
            if (birthdays.isNotEmpty)
              _caps(
                birthdays.length == 1
                    ? '${outing.displayName(birthdays.first.id)} pays 0'
                    : '${birthdays.length} pay 0',
                foot,
              ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Vote ----

/// "Where to?": the places as a live scoreboard. The leader's votes are
/// flip digits; tap a row (or its button) to vote.
class VoteCard extends StatelessWidget {
  const VoteCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final going = outing.goingIds;
    final voted = going.where(outing.votes.containsKey).length;
    final total = going.length;
    final organizer = outing.isOrganizer
        ? 'You pick the place when you are ready.'
        : '${outing.member(outing.organizerId).name} picks the place '
              'when everyone has voted.';

    void vote(Venue venue) {
      final actions = context.read<OutingsProvider>();
      final previous = outing.votes[outing.currentUserId];
      if (previous == venue.id) return;
      actions.vote(outing.id, venue.id);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('You voted for ${venue.name}.'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () => actions.restoreVote(outing.id, previous),
            ),
          ),
        );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Where to?'),
        const SizedBox(height: 4),
        Text(
          'Tap a place to vote. $organizer',
          style: context.text.bodyMedium?.copyWith(
            color: context.matchDay.muted,
          ),
        ),
        const SizedBox(height: 12),
        ScoreboardPanel(
          label: 'Live vote',
          value: '$voted of $total voted',
          children: [
            for (final venue in outing.candidates)
              _VoteRow(outing: outing, venue: venue, onVote: () => vote(venue)),
          ],
        ),
      ],
    );
  }
}

class _VoteRow extends StatelessWidget {
  const _VoteRow({
    required this.outing,
    required this.venue,
    required this.onVote,
  });

  final Outing outing;
  final Venue venue;
  final VoidCallback onVote;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final votes = outing.votesFor(venue.id);
    final isMine = outing.votes[outing.currentUserId] == venue.id;
    final isLeading = votes > 0 && outing.leadingVenue.id == venue.id;
    // Only people going count (as in the header and `leadingVenue`).
    final voters = [
      for (final m in outing.goingMembers)
        if (outing.goingVotes[m.id] == venue.id) m,
    ];
    final going = outing.goingIds.length;
    final details = [
      venue.kind.label,
      venue.area,
      if (venue.needsPreorder) 'order ahead',
      venue.policyLabel,
    ].join(' · ');
    final small = context.text.bodyMedium?.copyWith(
      color: md.scoreboardMuted,
      fontSize: 12,
    );
    final voterNames = [for (final m in voters) outing.displayName(m.id)];

    return Semantics(
      selected: isMine,
      button: true,
      label:
          '${venue.name}, $details, '
          '$votes ${votes == 1 ? 'vote' : 'votes'}'
          '${isMine ? ', your vote' : ''}'
          '${isLeading ? ', leading' : ''}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onVote,
        child: Container(
          color: isLeading ? md.amber.withValues(alpha: .1) : null,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _caps(
                          venue.name,
                          context
                              .amountStyle(
                                22,
                                color: isLeading ? md.amber : md.onScoreboard,
                              )
                              .copyWith(height: 1),
                        ),
                        const SizedBox(height: 4),
                        Text(details, style: small),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  // One set of flip digits on the page: the leader's.
                  if (isLeading)
                    FlipDigits('$votes', size: FlipSize.l)
                  else
                    Text(
                      '$votes',
                      style: context.amountStyle(30, color: md.onScoreboard),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (var i = 0; i < going; i++) ...[
                    if (i > 0) const SizedBox(width: 3),
                    Expanded(
                      child: Container(
                        height: 8,
                        decoration: BoxDecoration(
                          color: i < voters.length
                              ? md.people[voters[i].colorIndex %
                                    md.people.length]
                              : md.onScoreboard.withValues(alpha: .1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (voters.isNotEmpty) ...[
                    AvatarStack(members: voters, size: 30, ring: md.scoreboard),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      voters.isEmpty ? 'No votes yet' : voterNames.join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: small,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (isMine)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: md.amber,
                        foregroundColor: MatchDayColors.ink,
                        minimumSize: const Size(48, 48),
                        textStyle: context.amountStyle(15),
                      ),
                      onPressed: onVote,
                      icon: const Icon(Icons.check, size: 18),
                      label: Text('Your vote'.toUpperCase()),
                    )
                  else
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: md.onScoreboard.withValues(alpha: .08),
                        foregroundColor: md.onScoreboard,
                        side: BorderSide(
                          color: md.onScoreboard.withValues(alpha: .25),
                        ),
                        minimumSize: const Size(48, 48),
                        textStyle: context.amountStyle(15),
                      ),
                      onPressed: onVote,
                      child: Text('Vote here'.toUpperCase()),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- Order ----

/// "Your turn": a navy strip that sends you to the menu, or says what you
/// ordered once your order is in.
class OrderCard extends StatelessWidget {
  const OrderCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final me = outing.currentUserId;
    final mine = outing.hasConfirmedOrder(me);
    final missing = outing.goingIds.length - outing.ordersConfirmedCount;
    final String overline;
    final String title;
    if (mine) {
      overline = 'Your order';
      // Own dishes plus an equal part of every shared dish.
      title = '${outing.orderPartOf(me).format()} before service and VAT';
    } else {
      overline = 'Your turn';
      title = missing == 1
          ? 'You’re the last to order'
          : '${outing.likelyVenue.name} asks everyone to order before you '
                'go.';
    }

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 12, 12),
      decoration: BoxDecoration(
        color: md.scoreboard,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _caps(overline, context.overline(color: md.amber)),
                const SizedBox(height: 4),
                Text(
                  title,
                  style: context.text.bodyLarge?.copyWith(
                    color: md.onScoreboard,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (!mine && outing.isGoing) ...[
            const SizedBox(width: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: md.amber,
                foregroundColor: MatchDayColors.ink,
                minimumSize: const Size(48, 48),
                textStyle: context.amountStyle(15),
              ),
              onPressed: () => Navigator.pushNamed(
                context,
                Routes.menu,
                arguments: outing.id,
              ),
              child: Text('Open menu'.toUpperCase()),
            ),
          ],
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ Deposits ----

/// Dishes friends want to share with you: Accept or Decline each one. You
/// pay part of a shared dish only after accepting it.
class ShareRequestsCard extends StatelessWidget {
  const ShareRequestsCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final venue = outing.likelyVenue;
    final requests = outing.shareRequests;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _caps('Share a dish?', context.overline(color: md.amberText)),
            for (final r in requests) ...[
              const SizedBox(height: 10),
              Builder(
                builder: (context) {
                  final dish = venue.menuItem(r.dishId);
                  final total = dish.price * r.quantity;
                  final ways = outing
                      .sharersOf(r.adder, r.dishId, null, true)
                      .length;
                  final each = Money.egp(
                    ((total.piastres ~/ ways) + 50) ~/ 100,
                  );
                  final name = r.quantity > 1
                      ? '${r.quantity} × ${dish.name}'
                      : dish.name;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${outing.displayName(r.adder)} wants to share $name '
                        'with you',
                        style: context.text.bodyLarge,
                      ),
                      Text(
                        '${total.format()} split $ways ways · '
                        '≈ ${each.format()} each, before service and VAT',
                        style: context.text.bodyMedium?.copyWith(
                          color: md.muted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                              ),
                              onPressed: () =>
                                  context.read<OutingsProvider>().answerShare(
                                    outing.id,
                                    r.adder,
                                    r.dishId,
                                    accept: false,
                                  ),
                              child: const Text('Decline'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                              ),
                              onPressed: () =>
                                  context.read<OutingsProvider>().answerShare(
                                    outing.id,
                                    r.adder,
                                    r.dishId,
                                    accept: true,
                                  ),
                              child: const Text('Accept'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Deposits as a scoreboard: your deposit in flip digits, then everyone's
/// seat with a badge and a word (Paid, InstaPay pending, Not paid).
class DepositsCard extends StatelessWidget {
  const DepositsCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final me = outing.currentUserId;
    final full = outing.paysInFull;
    final going = outing.goingMembers;
    final open = outing.status == OutingStatus.deposits;
    final mine = outing.prepaymentOf(me);
    final muted = context.text.bodyMedium?.copyWith(
      color: md.scoreboardMuted,
      fontSize: 12,
    );

    final panel = ScoreboardPanel(
      label: '${outing.name} · ${outing.venueName}',
      value: '${outing.depositsPaidCount} of ${going.length} paid',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (open && outing.isGoing) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _caps(
                            full ? 'Your share now' : 'Your deposit',
                            context.overline(color: md.scoreboardMuted),
                          ),
                          const SizedBox(height: 4),
                          FlipDigits(
                            mine.formatNumber(),
                            size: FlipSize.l,
                            unit: 'EGP',
                            semanticsLabel: mine.format(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 120,
                      child: Text(
                        full
                            ? 'Your items, shared part, service and VAT'
                            : 'Comes off your share of the bill',
                        textAlign: TextAlign.end,
                        style: muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text:
                          '${outing.depositsCollected.formatNumber()} / '
                          '${outing.depositsTotal.formatNumber()}',
                      style: context.amountStyle(15, color: md.onScoreboard),
                    ),
                    TextSpan(
                      text: full
                          ? ' EGP collected'
                          : ' EGP collected · '
                                '${outing.depositAmount.format()} each',
                    ),
                  ],
                ),
                style: muted?.copyWith(fontSize: 13),
              ),
            ],
          ),
        ),
        _DepositSeats(outing: outing),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (outing.hasPendingDeposit(me)) ...[
          _InstapayPending(outing: outing),
          const SizedBox(height: 14),
        ],
        panel,
        if (open) ...[
          const SizedBox(height: 8),
          Text(
            full
                ? '${outing.likelyVenue.name} accepted the booking. Everyone '
                      'pays their whole share of the pre-order now; once '
                      'everyone has paid, you are booked.'
                : '${outing.likelyVenue.name} accepted the booking. Once '
                      'everyone has paid their deposit, you are booked.',
            style: context.text.bodyMedium?.copyWith(color: md.muted),
          ),
        ],
      ],
    );
  }
}

/// Everyone going in a row of cells: avatar with a badge, name, status.
class _DepositSeats extends StatelessWidget {
  const _DepositSeats({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final going = outing.goingMembers;
    final style = context
        .amountStyle(12, color: md.scoreboardMuted, weight: FontWeight.w600)
        .copyWith(letterSpacing: 12 * .06, height: 1.2);
    final perRow = going.length < 4 ? going.length : 4;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth / (perRow < 1 ? 1 : perRow);
        return Wrap(
          children: [
            for (final m in going)
              SizedBox(
                width: width,
                child: MergeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 12,
                    ),
                    child: Column(
                      children: [
                        _BadgedAvatar(
                          member: m,
                          badge: _isBirthday(outing, m.id)
                              ? SeatBadge.birthday
                              : outing.hasPaidDeposit(m.id)
                              ? SeatBadge.done
                              : outing.hasPendingDeposit(m.id)
                              ? SeatBadge.waiting
                              : null,
                        ),
                        const SizedBox(height: 6),
                        _caps(
                          outing.displayName(m.id),
                          style.copyWith(color: md.onScoreboard),
                          align: TextAlign.center,
                        ),
                        _caps(
                          outing.hasPaidDeposit(m.id)
                              ? 'Paid'
                              : outing.hasPendingDeposit(m.id)
                              ? 'InstaPay pending'
                              : 'Not paid',
                          style,
                          align: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A person's avatar with a small status badge (check, clock or cake).
class _BadgedAvatar extends StatelessWidget {
  const _BadgedAvatar({required this.member, this.badge});

  final Member member;
  final SeatBadge? badge;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final badge = this.badge;
    return SizedBox(
      width: 40,
      height: 40,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          PersonAvatar(name: member.name, colorIndex: member.colorIndex),
          if (badge != null)
            PositionedDirectional(
              end: -4,
              bottom: -4,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: badge == SeatBadge.waiting ? md.amber : md.ok,
                  shape: BoxShape.circle,
                  border: Border.all(color: md.scoreboard, width: 2),
                ),
                child: Icon(
                  switch (badge) {
                    SeatBadge.done => Icons.check,
                    SeatBadge.waiting => Icons.schedule,
                    SeatBadge.birthday => Icons.cake_outlined,
                  },
                  size: 12,
                  color: badge == SeatBadge.waiting
                      ? MatchDayColors.ink
                      : md.scoreboard,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Waiting for Café Nile": your InstaPay deposit is sent and the venue
/// still has to confirm it.
class _InstapayPending extends StatelessWidget {
  const _InstapayPending({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final venueId = outing.venueId;
    final venue = venueId == null
        ? null
        : context.read<VenuesProvider?>()?.tryById(venueId);
    final address = venue?.instapay ?? outing.venue?.instapay;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: md.warnTint,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Icons.hourglass_top, color: md.warn),
            ),
            const SizedBox(width: 12),
            Expanded(child: _Heading('Waiting for ${outing.venueName}')),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'They check their InstaPay and confirm here.',
          style: context.text.bodyMedium?.copyWith(color: md.muted),
        ),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const StatusChip(ChipStatus.instapayPending),
                const SizedBox(height: 10),
                _InfoLine(
                  'You sent',
                  outing.prepaymentOf(outing.currentUserId).format(),
                ),
                if (address != null && address.isNotEmpty)
                  _InfoLine('To', address),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: md.fill,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 20, color: md.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'If they mark it “Not received”, send again or pay by '
                  'card. Nothing is charged twice.',
                  style: context.text.bodyMedium,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// "You sent ........ 100 EGP".
class _InfoLine extends StatelessWidget {
  const _InfoLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Text(
              label,
              style: context.amountStyle(
                16,
                color: md.muted,
                weight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 10),
            const Spacer(),
            Flexible(
              flex: 4,
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: context.amountStyle(16, weight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- Booked ----

/// The booking step, by status: waiting for the venue, not accepted (with
/// the venue's reason and, for the organizer, "Ask again"), cancelled, or
/// booked (the ticket).
class BookedCard extends StatelessWidget {
  const BookedCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final venue = outing.likelyVenue;
    final organizer = outing.member(outing.organizerId).name;
    switch (outing.status) {
      case OutingStatus.pendingVenue:
        return _BookingNote(
          icon: Icons.hourglass_top,
          background: md.warnTint,
          foreground: md.warn,
          title: 'Waiting for ${venue.name}',
          body:
              '${venue.name} will accept or turn down the booking. '
              'Nobody pays anything until they accept.',
        );
      case OutingStatus.rejected:
        return _NotAcceptedCard(outing: outing);
      case OutingStatus.cancelled:
        return _BookingNote(
          icon: Icons.event_busy,
          background: md.fill,
          foreground: md.muted,
          title: 'This outing was cancelled',
          body: outing.isOrganizer
              ? 'You cancelled it. Nothing more to do.'
              : '$organizer cancelled it. Nothing more to do.',
        );
      default:
        break;
    }
    final date = outing.date;
    final table = outing.tableLabel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StadiumTicket(
          scoreboard: true,
          stripStart: '5rooga · Booked',
          stripEnd: venue.area,
          title: venue.name,
          fields: [
            TicketField(
              'Date',
              date == null ? 'TBD' : '${Dates.weekdayShort(date)} ${date.day}',
            ),
            TicketField('Kick-off', date == null ? 'TBD' : Dates.time(date)),
            TicketField('Table', table ?? '—'),
          ],
          stubLabel: 'Admit',
          stubValue: '${outing.goingIds.length}',
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.event_available, size: 20, color: md.ok),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'You are booked at ${venue.name}',
                    style: context.text.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (table != null)
                    Text('Your table: $table', style: context.text.bodyMedium),
                  Text(
                    venue.needsDeposit
                        ? 'Deposits come off each person\'s share of the bill.'
                        : venue.paysInFull
                        ? 'The pre-order is paid. Only extras are left.'
                        : 'See you there!',
                    style: context.text.bodyMedium?.copyWith(color: md.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A tinted box with an icon, a title and one line of explanation.
class _BookingNote extends StatelessWidget {
  const _BookingNote({
    required this.icon,
    required this.background,
    required this.foreground,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final Color background;
  final Color foreground;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: foreground),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: context.text.titleLarge?.copyWith(height: 1.2),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          body,
          style: context.text.bodyMedium?.copyWith(
            color: context.matchDay.muted,
          ),
        ),
      ],
    );
  }
}

/// The venue turned the booking down: their reason, and for the organizer
/// a way to ask again (usually after changing the date).
class _NotAcceptedCard extends StatelessWidget {
  const _NotAcceptedCard({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final venue = outing.likelyVenue;
    final reason = outing.rejectReason;
    final organizer = outing.member(outing.organizerId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: context.colors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: md.err, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.block, size: 20, color: md.err),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "${venue.name} can't take you",
                      style: context.text.titleMedium?.copyWith(color: md.err),
                    ),
                  ),
                ],
              ),
              if (reason != null && reason.isNotEmpty) ...[
                const SizedBox(height: 12),
                MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _caps(
                        'The venue’s reason',
                        context.overline(color: md.err),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '“$reason”',
                        style: context
                            .amountStyle(20, weight: FontWeight.w600)
                            .copyWith(height: 1.3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  venue.name,
                  style: context.text.bodyMedium?.copyWith(
                    color: md.muted,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PersonAvatar(
                  name: organizer.name,
                  colorIndex: organizer.colorIndex,
                  size: 40,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        outing.isOrganizer
                            ? 'You choose what’s next'
                            : '${organizer.name} is choosing what’s next',
                        style: context.text.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        outing.isOrganizer
                            ? 'Change the date if you need to, then ask '
                                  '${venue.name} again.'
                            : '${organizer.name} can change the plan and ask '
                                  'again.',
                        style: context.text.bodyMedium?.copyWith(
                          color: md.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (outing.isOrganizer) ...[
          const SizedBox(height: 14),
          FilledButton.tonal(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: () {
              context.read<OutingsProvider>().askAgain(outing.id);
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(content: Text('Asked ${venue.name} again.')),
                );
            },
            child: const Text('Ask again'),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------- Live table ----

/// The match centre while you're at the table: how many dishes are
/// served, per person, and what the kitchen has sent out.
class LiveTableCard extends StatelessWidget {
  const LiveTableCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final lines = outing.orderLines;
    final venue = outing.likelyVenue;
    final served = [
      for (final l in lines)
        if (outing.served.contains(l.key)) l,
    ];
    final coming = [
      for (final l in lines)
        if (!outing.served.contains(l.key)) l,
    ];
    final soFar = Money.sum(outing.items.map((i) => i.price));

    String dish(OrderLine l) {
      final name = venue.menuItem(l.dishId).name;
      return l.quantity > 1 ? '${l.quantity} × $name' : name;
    }

    String whose(OrderLine l) => l.ownerId == outing.currentUserId
        ? 'Your'
        : '${outing.displayName(l.ownerId)}’s';

    String stillComing(OrderLine l) => l.shared
        ? '${dish(l).toLowerCase()} '
              '(${outing.sharedLabel(l.ownerId, l.dishId).toLowerCase()})'
        : '${l.ownerId == outing.currentUserId ? 'your' : whose(l)} '
              '${dish(l).toLowerCase()}';

    int count(String id, {required bool servedOnly}) => lines
        .where(
          (l) =>
              !l.shared &&
              l.ownerId == id &&
              (!servedOnly || outing.served.contains(l.key)),
        )
        .length;

    final people = outing.goingMembers;
    final cell = context
        .amountStyle(12, color: md.muted, weight: FontWeight.w600)
        .copyWith(letterSpacing: 12 * .06);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScoreboardPanel(
          label: 'Live table',
          value: outing.tableLabel,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _caps(
                          'Served',
                          context.overline(color: md.scoreboardMuted),
                        ),
                        const SizedBox(height: 4),
                        FlipDigits(
                          '${served.length}/${lines.length}',
                          size: FlipSize.m,
                          semanticsLabel:
                              '${served.length} of ${lines.length} served',
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _caps(
                        'Table so far',
                        context.overline(color: md.scoreboardMuted),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        soFar.format(),
                        style: context.amountStyle(24, color: md.onScoreboard),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (var i = 0; i < people.length && i < 4; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: MergeSemantics(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: context.colors.surfaceContainerLowest,
                      border: Border.all(color: md.line),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        PersonAvatar(
                          name: people[i].name,
                          colorIndex: people[i].colorIndex,
                          size: 30,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${count(people[i].id, servedOnly: true)} / '
                          '${count(people[i].id, servedOnly: false)}',
                          semanticsLabel:
                              '${outing.displayName(people[i].id)}: '
                              '${count(people[i].id, servedOnly: true)} of '
                              '${count(people[i].id, servedOnly: false)} '
                              'served',
                          style: cell,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Text('LIVE FEED', style: context.overline()),
        const SizedBox(height: 6),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: served.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Nothing served yet.',
                      style: context.text.bodyMedium?.copyWith(color: md.muted),
                    ),
                  )
                : Semantics(
                    liveRegion: true,
                    child: LiveFeed(
                      // No serving times are stored: newest order line
                      // first, without a time.
                      events: [
                        for (final l in served.reversed)
                          l.shared
                              ? LiveFeedEvent(
                                  time: '',
                                  who: dish(l),
                                  what: 'served to the table',
                                )
                              : LiveFeedEvent(
                                  time: '',
                                  who: whose(l),
                                  what: '${dish(l).toLowerCase()} served',
                                ),
                      ],
                    ),
                  ),
          ),
        ),
        if (coming.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'Still coming: ${coming.map(stillComing).join(', ')}.',
            style: context.text.bodyMedium?.copyWith(
              color: md.muted,
              fontSize: 12,
            ),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- Bill ----

/// "Your share so far", with a way into the bill. Lets people pay ahead.
class MyShareCard extends StatelessWidget {
  const MyShareCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final outings = context.watch<OutingsProvider>();
    // Once the bill is closed its snapshot is what everyone pays.
    final me = outing.currentUserId;
    final Money myShare =
        (outing.closedBill?.shares[me] ??
                splitBill(outings.byId(outing.id).bill).shareOf(me))
            .toPay;
    final status = outing.statusOf(outing.currentUserId);
    final note = switch (status) {
      PaymentStatus.paidOnline => 'Paid by card. Nothing more to do.',
      PaymentStatus.paidCash => 'Paid in cash. Nothing more to do.',
      PaymentStatus.paidInstapay => 'Paid by InstaPay. Nothing more to do.',
      PaymentStatus.cashPending => 'Paying cash · waiting for the venue.',
      PaymentStatus.instapayPending =>
        'Paid by InstaPay · waiting for the venue to confirm.',
      PaymentStatus.notPaid when _nothingToPay(outing, outing.currentUserId) =>
        myShare.isNegative
            ? '${outing.venueName} gives you ${(-myShare).format()} back.'
            : 'Your deposit covers it. Nothing to pay.',
      PaymentStatus.notPaid =>
        'Includes service and VAT, minus your deposit. '
            '${outings.paymentsOpen(outing) ? 'Pay now or at the venue.' : 'You pay once the bill is closed.'}',
    };

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            Navigator.pushNamed(context, Routes.bill, arguments: outing.id),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('YOUR SHARE', style: context.overline()),
                    const SizedBox(height: 4),
                    Text(
                      myShare.format(),
                      style: context.amountStyle(34).copyWith(height: 1),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      note,
                      style: context.text.bodyMedium?.copyWith(color: md.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right, color: md.muted),
            ],
          ),
        ),
      ),
    );
  }
}
