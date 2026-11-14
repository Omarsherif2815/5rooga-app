import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/money.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/person_avatar.dart';
import '../../logic/split.dart';

/// A card with a title row (title on the left, [trailing] on the right).
class _StageCard extends StatelessWidget {
  const _StageCard({
    required this.title,
    required this.children,
    this.trailing,
    this.subtitle,
  });

  final String title;
  final String? trailing;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg + 2,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: context.text.titleMedium)),
                if (trailing != null)
                  Text(trailing!, style: context.text.titleMedium),
              ],
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!, style: context.text.bodySmall),
            ],
            const SizedBox(height: AppSpacing.md),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// A row of small bars, one per person going, filled when [done] is true
/// for them.
class _MemberBars extends StatelessWidget {
  const _MemberBars({required this.outing, required this.done});

  final Outing outing;
  final bool Function(String memberId) done;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final children = <Widget>[];
    for (final m in outing.goingMembers) {
      if (children.isNotEmpty) {
        children.add(const SizedBox(width: AppSpacing.xs));
      }
      children.add(
        Expanded(
          child: Container(
            height: 8,
            decoration: BoxDecoration(
              color: done(m.id) ? scheme.primary : scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
      );
    }
    // The card's "x of y" text says the same thing in words.
    return ExcludeSemantics(child: Row(children: children));
  }
}

/// One member with a done / waiting status on the right.
class _MemberStatusRow extends StatelessWidget {
  const _MemberStatusRow({
    required this.outing,
    required this.member,
    required this.done,
    required this.doneLabel,
    required this.waitingLabel,
  });

  final Outing outing;
  final Member member;
  final bool done;
  final String doneLabel;
  final String waitingLabel;

  @override
  Widget build(BuildContext context) {
    final app = context.appColors;
    final strong = context.text.bodyLarge?.copyWith(
      fontWeight: FontWeight.w600,
    );

    return MergeSemantics(
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        minTileHeight: 64,
        leading: PersonAvatar(name: member.name, colorIndex: member.colorIndex),
        title: Text(
          outing.displayName(member.id),
          style: context.text.bodyLarge?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w400,
          ),
        ),
        trailing: done
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check, size: 20, color: app.success),
                  const SizedBox(width: AppSpacing.sm),
                  Text(doneLabel, style: strong?.copyWith(color: app.success)),
                ],
              )
            : Text(waitingLabel, style: strong?.copyWith(color: app.warning)),
      ),
    );
  }
}

// ---------------------------------------------------------------- Vote ----

/// "Where should we go?": one option per place; tap to vote.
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

    return _StageCard(
      title: 'Where should we go?',
      trailing: '$voted of $total voted',
      subtitle: 'Tap a place to vote. $organizer',
      children: [
        for (final venue in outing.candidates)
          _VoteOption(
            outing: outing,
            venue: venue,
            onTap: () {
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
            },
          ),
      ],
    );
  }
}

class _VoteOption extends StatelessWidget {
  const _VoteOption({
    required this.outing,
    required this.venue,
    required this.onTap,
  });

  final Outing outing;
  final Venue venue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final votes = outing.votesFor(venue.id);
    final isMine = outing.votes[outing.currentUserId] == venue.id;
    final isLeading = votes > 0 && outing.leadingVenue.id == venue.id;
    // Only people going count (as in the header and `leadingVenue`).
    final voters = [
      for (final e in outing.goingVotes.entries)
        if (e.value == venue.id) outing.displayName(e.key),
    ];
    final going = outing.goingIds.length;
    final details = [
      venue.kind.label,
      venue.area,
      if (venue.needsPreorder) 'order ahead',
      venue.policyLabel,
    ].join(' · ');

    return Semantics(
      selected: isMine,
      button: true,
      label:
          '${venue.name}, $details, '
          '$votes ${votes == 1 ? 'vote' : 'votes'}'
          '${isMine ? ', your vote' : ''}'
          '${isLeading ? ', leading' : ''}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Material(
          color: isMine ? scheme.primaryContainer : scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.control),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        isMine
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        color: isMine ? scheme.primary : scheme.outline,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(venue.name, style: context.text.bodyLarge),
                            Text(details, style: context.text.bodySmall),
                          ],
                        ),
                      ),
                      Text(
                        '$votes ${votes == 1 ? 'vote' : 'votes'}',
                        style: context.text.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LinearProgressIndicator(
                    value: going == 0 ? 0 : votes / going,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(3),
                    backgroundColor: scheme.surface,
                  ),
                  if (voters.isNotEmpty || isLeading) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      [
                        if (isLeading) 'Leading',
                        if (voters.isNotEmpty) voters.join(', '),
                      ].join(' · '),
                      style: context.text.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- Order ----

/// Who has ordered from the menu.
class OrderCard extends StatelessWidget {
  const OrderCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final me = outing.currentUserId;
    final ordered = outing.ordersConfirmedCount;
    final total = outing.goingIds.length;
    final myTotal = outing.ownOrderTotal(me);

    return _StageCard(
      title: 'Order ahead',
      trailing: '$ordered of $total ordered',
      subtitle: outing.hasConfirmedOrder(me)
          ? 'Your order: ${myTotal.format()} before service and VAT.'
          : '${outing.likelyVenue.name} asks everyone to order before you '
                'go.',
      children: [
        _MemberBars(outing: outing, done: outing.hasConfirmedOrder),
        const SizedBox(height: AppSpacing.sm),
        for (final m in outing.goingMembers)
          _MemberStatusRow(
            outing: outing,
            member: m,
            done: outing.hasConfirmedOrder(m.id),
            doneLabel: 'Ordered',
            waitingLabel: 'Not yet',
          ),
      ],
    );
  }
}

// ------------------------------------------------------------ Deposits ----

/// Who has paid their deposit (or, at a venue that takes full payment,
/// their whole pre-order share).
class DepositsCard extends StatelessWidget {
  const DepositsCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final full = outing.paysInFull;
    return _StageCard(
      title: full ? 'Pay before' : 'Deposits',
      trailing: '${outing.depositsPaidCount} of ${outing.goingIds.length} paid',
      children: [
        if (outing.status == OutingStatus.deposits) ...[
          Text(
            full
                ? '${outing.likelyVenue.name} accepted the booking. Everyone '
                      'pays their whole share of the pre-order now; once '
                      'everyone has paid, you are booked.'
                : '${outing.likelyVenue.name} accepted the booking. Once '
                      'everyone has paid their deposit, you are booked.',
            style: context.text.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        _MemberBars(outing: outing, done: outing.hasPaidDeposit),
        const SizedBox(height: AppSpacing.sm),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text:
                    '${outing.depositsCollected.formatNumber()} / '
                    '${outing.depositsTotal.formatNumber()}',
                style: context.amountStyle(15, color: scheme.onSurfaceVariant),
              ),
              TextSpan(
                text: full
                    ? ' EGP collected'
                    : ' EGP collected · ${outing.depositAmount.format()} each',
              ),
            ],
          ),
          style: context.text.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final m in outing.goingMembers)
          _MemberStatusRow(
            outing: outing,
            member: m,
            done: outing.hasPaidDeposit(m.id),
            doneLabel: 'Paid',
            waitingLabel: outing.hasPendingDeposit(m.id)
                ? 'InstaPay pending'
                : 'Due · ${outing.prepaymentOf(m.id).format()}',
          ),
      ],
    );
  }
}

// -------------------------------------------------------------- Booked ----

/// The booking step, by status: waiting for the venue, not accepted (with
/// the venue's reason and, for the organizer, "Ask again"), cancelled, or
/// "You're booked".
class BookedCard extends StatelessWidget {
  const BookedCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final app = context.appColors;
    final scheme = context.colors;
    final venue = outing.likelyVenue;
    final organizer = outing.member(outing.organizerId).name;
    switch (outing.status) {
      case OutingStatus.pendingVenue:
        return _BookingNote(
          icon: Icons.hourglass_top,
          background: app.warningContainer,
          foreground: app.onWarningContainer,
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
          background: scheme.surfaceContainer,
          foreground: scheme.onSurface,
          title: 'This outing was cancelled',
          body: outing.isOrganizer
              ? 'You cancelled it. Nothing more to do.'
              : '$organizer cancelled it. Nothing more to do.',
        );
      default:
        break;
    }
    final table = outing.tableLabel;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: app.successContainer,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Row(
        children: [
          Icon(Icons.event_available, color: app.onSuccessContainer),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'You are booked at ${venue.name}',
                  style: context.text.bodyLarge?.copyWith(
                    color: app.onSuccessContainer,
                  ),
                ),
                if (table != null)
                  Text(
                    'Your table: $table',
                    style: context.text.bodyMedium?.copyWith(
                      color: app.onSuccessContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                Text(
                  venue.needsDeposit
                      ? 'Deposits come off each person\'s share of the bill.'
                      : venue.paysInFull
                      ? 'The pre-order is paid. Only extras are left.'
                      : 'See you there!',
                  style: context.text.bodySmall?.copyWith(
                    color: app.onSuccessContainer,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A coloured box with an icon, a title and one line of explanation.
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
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Row(
        children: [
          Icon(icon, color: foreground),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.text.bodyLarge?.copyWith(color: foreground),
                ),
                Text(
                  body,
                  style: context.text.bodySmall?.copyWith(color: foreground),
                ),
              ],
            ),
          ),
        ],
      ),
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
    final scheme = context.colors;
    final venue = outing.likelyVenue;
    final reason = outing.rejectReason;
    final organizer = outing.member(outing.organizerId).name;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.event_busy, color: scheme.error),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    "${venue.name} can't take you",
                    style: context.text.titleMedium?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
              ],
            ),
            if (reason != null && reason.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(AppRadius.small),
                ),
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Their reason'.toUpperCase(),
                        style: context.text.labelSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(reason, style: context.text.bodyMedium),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Text(
              outing.isOrganizer
                  ? 'Change the date if you need to, then ask '
                        '${venue.name} again.'
                  : '$organizer can change the plan and ask again.',
              style: context.text.bodySmall,
            ),
            if (outing.isOrganizer) ...[
              const SizedBox(height: AppSpacing.md),
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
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
        ),
      ),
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
    final outings = context.watch<OutingsProvider>();
    final split = splitBill(outings.byId(outing.id).bill);
    final Money myShare = split.shareOf(outing.currentUserId).toPay;
    final status = outing.statusOf(outing.currentUserId);
    final note = switch (status) {
      PaymentStatus.paidOnline => 'Paid by card. Nothing more to do.',
      PaymentStatus.paidCash => 'Paid in cash. Nothing more to do.',
      PaymentStatus.paidInstapay => 'Paid by InstaPay. Nothing more to do.',
      PaymentStatus.cashPending => 'Paying cash · waiting for the venue.',
      PaymentStatus.instapayPending =>
        'Paid by InstaPay · waiting for the venue to confirm.',
      PaymentStatus.notPaid =>
        'Includes service and VAT, minus your deposit. '
            '${outings.paymentsOpen(outing) ? 'Pay now or at the venue.' : 'You pay once the bill is closed.'}',
    };

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            Navigator.pushNamed(context, Routes.bill, arguments: outing.id),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your share'.toUpperCase(),
                      style: context.text.labelSmall,
                    ),
                    const SizedBox(height: 2),
                    AmountText(
                      myShare,
                      size: 24,
                      color: context.colors.primary,
                    ),
                    const SizedBox(height: 2),
                    Text(note, style: context.text.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(Icons.chevron_right, color: context.colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
