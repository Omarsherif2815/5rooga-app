import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/avatar_stack.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/ticket_card.dart';
import 'edit_outing_sheet.dart';
import 'outing_steps.dart';
import 'stage_cards.dart';

/// "Outing": when and where, which step it is at, the card for that step,
/// and one clear next action at the bottom.
class OutingScreen extends StatelessWidget {
  const OutingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // The outing id comes in as the route's arguments (see router.dart).
    final outingId = ModalRoute.of(context)!.settings.arguments! as String;
    final outing = context.watch<OutingsProvider>().byId(outingId);
    final stages = outing.stages;
    final reached = stages.indexOf(outing.stage);
    bool hasReached(OutingStage s) =>
        stages.contains(s) && stages.indexOf(s) <= reached;
    final hasBill = outing.items.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Outing'),
        actions: [
          if (outing.isOrganizer)
            IconButton(
              tooltip: 'Edit outing',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => showEditOutingSheet(context, outing),
            ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          _HeaderTicket(outing: outing),
          const SizedBox(height: AppSpacing.cardGap + 2),
          OutingSteps(
            stages: stages,
            current: outing.stage,
            tappable: {if (hasBill) OutingStage.bill},
            onStepTap: (_) =>
                Navigator.pushNamed(context, Routes.bill, arguments: outing.id),
          ),
          for (final card in [
            if (outing.isVoting) VoteCard(outing: outing),
            if (hasBill) MyShareCard(outing: outing),
            if (outing.stage == OutingStage.booked) BookedCard(outing: outing),
            if (outing.stage == OutingStage.order) OrderCard(outing: outing),
            if (hasReached(OutingStage.deposits)) DepositsCard(outing: outing),
          ]) ...[const SizedBox(height: AppSpacing.cardGap + 2), card],
        ],
      ),
      bottomNavigationBar: _BottomBar(outing: outing),
    );
  }
}

/// Date box, name, place and time above the cut; organiser below it.
class _HeaderTicket extends StatelessWidget {
  const _HeaderTicket({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final organizer = outing.isOrganizer
        ? 'you'
        : outing.member(outing.organizerId).name;
    final secondary = context.text.bodyMedium?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    final date = outing.date;
    final people = outing.members.length;

    return TicketCard(
      first: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        child: Row(
          children: [
            _DateBox(date: date),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(outing.name, style: context.text.headlineSmall),
                  const SizedBox(height: 2),
                  Text(
                    outing.venue == null
                        ? 'Voting between ${outing.candidates.length} places'
                        : '${outing.venueName} · ${outing.venueArea}',
                    style: secondary,
                  ),
                  Text(
                    date == null
                        ? 'Date to be decided · $people people'
                        : '${Dates.weekdayAndTime(date)} · table for $people',
                    style: secondary,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AvatarStack(members: outing.members),
                ],
              ),
            ),
          ],
        ),
      ),
      second: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.xs,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: 'Organised by ',
                  children: [
                    TextSpan(
                      text: organizer,
                      style: TextStyle(
                        color: context.colors.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                style: secondary,
              ),
            ),
            if (outing.isLive) const StatusChip(ChipStatus.live),
          ],
        ),
      ),
    );
  }
}

/// "THU / 12 / NOV" in a primary-coloured box, or "DATE / TBD".
class _DateBox extends StatelessWidget {
  const _DateBox({required this.date});

  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    final date = this.date;
    final onPrimary = context.colors.onPrimary;
    final small = context.text.labelSmall?.copyWith(color: onPrimary);

    return Semantics(
      label: date == null ? 'Date to be decided' : Dates.short(date),
      excludeSemantics: true,
      child: Container(
        width: 64,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: context.colors.primary,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Column(
          children: [
            Text(
              date == null ? 'DATE' : Dates.weekdayShort(date).toUpperCase(),
              style: small,
            ),
            Text(
              date == null ? '?' : '${date.day}',
              style: context.amountStyle(28, color: onPrimary),
            ),
            Text(
              date == null ? 'TBD' : Dates.monthShort(date).toUpperCase(),
              style: small,
            ),
          ],
        ),
      ),
    );
  }
}

/// The one thing to do next, plus "View bill" when there is a bill.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final actions = context.read<OutingsProvider>();
    final me = outing.currentUserId;
    final hasBill = outing.items.isNotEmpty;

    // What to show: a main button (label + action), or a hint when the
    // user is waiting on someone else.
    String? label;
    VoidCallback? onPressed;
    String? hint;
    var showBillButton = hasBill;
    // The outlined button on the left, if any.
    String? secondLabel;
    IconData? secondIcon;
    VoidCallback? onSecond;

    if (outing.declined) {
      hint = 'You turned this invite down.';
    } else if (!outing.hasJoined) {
      label = 'Join outing';
      onPressed = () {
        actions.join(outing.id);
        _snack(
          context,
          'You joined ${outing.name}.',
          undo: () => actions.unjoin(outing.id),
        );
      };
      showBillButton = false;
      secondLabel = 'Not now';
      secondIcon = Icons.close;
      onSecond = () {
        _snack(
          context,
          'You turned down ${outing.name}.',
          undo: () => actions.undecline(outing.id),
        );
        Navigator.pop(context);
        actions.decline(outing.id);
      };
    } else {
      switch (outing.stage) {
        case OutingStage.vote:
          if (outing.isOrganizer) {
            final leader = outing.leadingVenue;
            label = 'Go with ${leader.name}';
            onPressed = () => _closeVote(context, actions, leader);
          } else {
            final organizer = outing.member(outing.organizerId).name;
            hint = outing.votes.containsKey(me)
                ? 'Thanks for voting! $organizer will pick the place.'
                : 'Tap a place above to vote.';
          }
        case OutingStage.order:
          label = outing.hasConfirmedOrder(me)
              ? 'Change my order'
              : 'Order from the menu';
          onPressed = () =>
              Navigator.pushNamed(context, Routes.menu, arguments: outing.id);
          showBillButton = false;
        case OutingStage.deposits:
          final missing = outing.members.length - outing.depositsPaid.length;
          if (!outing.hasPaidDeposit(me)) {
            label = 'Pay my deposit';
            onPressed = () => _payDeposit(context, actions);
          } else if (outing.isOrganizer && missing == 0) {
            label = 'Confirm booking';
            onPressed = () {
              actions.confirmBooking(outing.id);
              _snack(context, '${outing.venueName} is booked.');
            };
          } else if (missing > 0) {
            hint =
                'Your deposit is paid. Waiting for $missing more '
                '${missing == 1 ? 'person' : 'people'}.';
          } else {
            hint = 'Everyone paid. Waiting for the booking.';
          }
        case OutingStage.booked:
        case OutingStage.bill:
          if (hasBill) {
            label = 'View bill';
            onPressed = () =>
                Navigator.pushNamed(context, Routes.bill, arguments: outing.id);
            showBillButton = false;
          } else {
            hint = 'You are all set. See you there!';
          }
      }
    }

    if (showBillButton) {
      secondLabel = 'View bill';
      secondIcon = Icons.receipt_long_outlined;
      onSecond = () =>
          Navigator.pushNamed(context, Routes.bill, arguments: outing.id);
    }

    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.button),
    );
    const buttonSize = Size.fromHeight(AppSizes.buttonHeight);
    const buttonPadding = EdgeInsets.symmetric(horizontal: AppSpacing.md);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(top: BorderSide(color: context.colors.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hint != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Text(
                    hint,
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ),
              if (label != null || secondLabel != null)
                Row(
                  children: [
                    if (secondLabel != null)
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: buttonSize,
                            padding: buttonPadding,
                            shape: buttonShape,
                          ),
                          onPressed: onSecond,
                          icon: Icon(secondIcon),
                          label: Text(secondLabel),
                        ),
                      ),
                    if (secondLabel != null && label != null)
                      const SizedBox(width: AppSpacing.md),
                    if (label != null)
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: buttonSize,
                            padding: buttonPadding,
                            shape: buttonShape,
                          ),
                          onPressed: onPressed,
                          child: Text(label),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _closeVote(
    BuildContext context,
    OutingsProvider actions,
    Venue leader,
  ) async {
    final ok = await showConfirmSheet(
      context,
      title: 'Go with ${leader.name}?',
      lines: [
        for (final c in outing.candidates)
          (c.name, '${outing.votesFor(c.id)} votes'),
      ],
      note: 'This closes the vote for everyone.',
      confirmLabel: 'Close vote',
    );
    if (!ok || !context.mounted) return;
    actions.closeVote(outing.id);
    _snack(context, 'It\'s ${leader.name}!');
  }

  Future<void> _payDeposit(
    BuildContext context,
    OutingsProvider actions,
  ) async {
    final ok = await showConfirmSheet(
      context,
      title: 'Pay your deposit?',
      lines: [('Deposit', outing.depositAmount.format())],
      note: 'It comes off your share when the bill arrives.',
      confirmLabel: 'Pay ${outing.depositAmount.format()}',
    );
    if (!ok || !context.mounted) return;
    actions.payMyDeposit(outing.id);
    _snack(context, 'Deposit paid: ${outing.depositAmount.format()}.');
  }
}

void _snack(BuildContext context, String message, {VoidCallback? undo}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        action: undo == null
            ? null
            : SnackBarAction(label: 'Undo', onPressed: undo),
      ),
    );
}
