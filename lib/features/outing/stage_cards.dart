import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../data/outings_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/person_avatar.dart';
import '../bill/bill_controller.dart';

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

/// A row of small bars, one per member, filled when [done] is true for them.
class _MemberBars extends StatelessWidget {
  const _MemberBars({required this.outing, required this.done});

  final Outing outing;
  final bool Function(String memberId) done;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final children = <Widget>[];
    for (final m in outing.members) {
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
class VoteCard extends ConsumerWidget {
  const VoteCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final voted = outing.votes.length;
    final total = outing.members.length;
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
              final actions = ref.read(outingsProvider.notifier);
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
    final voters = [
      for (final e in outing.votes.entries)
        if (e.value == venue.id) outing.displayName(e.key),
    ];
    final details = [
      venue.kind.label,
      venue.area,
      if (venue.needsPreorder) 'order ahead',
      if (venue.needsDeposit) 'deposit ${venue.deposit.format()}',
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
                    value: votes / outing.members.length,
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
    final ordered = outing.ordersConfirmed.length;
    final total = outing.members.length;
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
        for (final m in outing.members)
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

/// Who has paid their deposit.
class DepositsCard extends StatelessWidget {
  const DepositsCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return _StageCard(
      title: 'Deposits',
      trailing:
          '${outing.depositsPaid.length} of ${outing.members.length} paid',
      children: [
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
                text:
                    ' EGP collected · '
                    '${outing.depositAmount.format()} each',
              ),
            ],
          ),
          style: context.text.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final m in outing.members)
          _MemberStatusRow(
            outing: outing,
            member: m,
            done: outing.hasPaidDeposit(m.id),
            doneLabel: 'Paid',
            waitingLabel: 'Due · ${outing.depositAmount.format()}',
          ),
      ],
    );
  }
}

// -------------------------------------------------------------- Booked ----

/// "You're booked" message.
class BookedCard extends StatelessWidget {
  const BookedCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final app = context.appColors;
    final venue = outing.likelyVenue;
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
                Text(
                  venue.needsDeposit
                      ? 'Deposits come off each person\'s share of the bill.'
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

// ---------------------------------------------------------------- Bill ----

/// "Your share so far", with a way into the bill. Lets people pay ahead.
class MyShareCard extends ConsumerWidget {
  const MyShareCard({super.key, required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final split = ref.watch(billSplitProvider(outing.id));
    final Money myShare = split.shareOf(outing.currentUserId).toPay;
    final status = outing.statusOf(outing.currentUserId);
    final note = switch (status) {
      PaymentStatus.paidOnline => 'Paid online. Nothing more to do.',
      PaymentStatus.paidCash => 'Paid in cash. Nothing more to do.',
      PaymentStatus.cashPending => 'Paying cash · waiting for the venue.',
      PaymentStatus.notPaid =>
        'Includes service and VAT, minus your deposit. '
            'Pay now or at the venue.',
    };

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(Routes.bill(outing.id)),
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
