import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../logic/split.dart';
import '../../providers/payments_provider.dart';
import '../../providers/venues_provider.dart';
import '../../router.dart';
import '../../services/backend_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/live_outing.dart';
import '../../widgets/match_timeline.dart';
import '../../widgets/pay_method_sheet.dart';
import '../../widgets/status_chip.dart';
import 'edit_outing_sheet.dart';
import 'stage_cards.dart';

/// "Outing": a navy header (status, where and when, the name and the
/// steps), the line-up drawn as the venue, the card for the current step,
/// and one clear next action at the bottom.
class OutingScreen extends StatelessWidget {
  const OutingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // The outing id comes in as the route's arguments (see router.dart).
    final outingId = ModalRoute.of(context)!.settings.arguments! as String;
    // Built only while the outing is loaded (a spinner, or "no longer
    // available", otherwise).
    return LiveOuting(
      outingId: outingId,
      builder: (context) => _page(context, outingId),
    );
  }

  Widget _page(BuildContext context, String outingId) {
    final outing = context.watch<OutingsProvider>().byId(outingId);
    final stages = outing.stages;
    final reached = stages.indexOf(outing.stage);
    bool hasReached(OutingStage s) =>
        stages.contains(s) && stages.indexOf(s) <= reached;
    final hasBill = outing.items.isNotEmpty;
    final cancelled = outing.status == OutingStatus.cancelled;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Light status bar icons on the navy header.
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        // The top row stays put (back is always in reach); the rest of the
        // navy header scrolls with the page.
        body: Column(
          children: [
            _TopBar(outing: outing),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  _Header(outing: outing),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final card in [
                          if (!outing.isVoting && !cancelled)
                            OutingScene(outing: outing),
                          if (outing.isVoting) VoteCard(outing: outing),
                          if (outing.isGoing &&
                              outing.shareRequests.isNotEmpty &&
                              (outing.status == OutingStatus.order ||
                                  outing.status == OutingStatus.deposits ||
                                  outing.status == OutingStatus.pendingVenue ||
                                  outing.status == OutingStatus.confirmed))
                            ShareRequestsCard(outing: outing),
                          if (outing.stage == OutingStage.order)
                            OrderCard(outing: outing),
                          // Only people going have a share (not an invite, not
                          // declined).
                          if (hasBill && outing.isGoing)
                            MyShareCard(outing: outing),
                          if (outing.stage == OutingStage.request ||
                              outing.stage == OutingStage.booked)
                            BookedCard(outing: outing),
                          if (outing.status == OutingStatus.confirmed &&
                              outing.orderLines.isNotEmpty)
                            LiveTableCard(outing: outing),
                          if (hasReached(OutingStage.deposits))
                            DepositsCard(outing: outing),
                        ]) ...[card, const SizedBox(height: 14)],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: _BottomBar(outing: outing),
      ),
    );
  }
}

/// The top of the navy header: back, the status chip and, for the
/// organizer, Edit.
class _TopBar extends StatelessWidget {
  const _TopBar({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return ColoredBox(
      color: md.scoreboard,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 8, 0),
          child: Row(
            children: [
              BackButton(color: md.onScoreboard),
              const Spacer(),
              if (outing.isLive) ...[
                const StatusChip(ChipStatus.live),
                const SizedBox(width: 6),
              ],
              StatusChip(
                ChipStatus.forOuting(outing.status),
                onScoreboard: true,
              ),
              if (outing.isOrganizer && outing.status != OutingStatus.cancelled)
                IconButton(
                  tooltip: 'Edit outing',
                  color: md.onScoreboard,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => showEditOutingSheet(context, outing),
                )
              else
                const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }
}

/// The rest of the navy header: venue · date · kick-off, the name in big
/// capitals, who organises, and the steps as a timeline (tap it for the
/// bill once there is one).
class _Header extends StatelessWidget {
  const _Header({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final date = outing.date;
    final info = [
      outing.venue == null
          ? 'Voting between ${outing.candidates.length} places'
          : outing.venueName,
      if (date == null) 'Date to be decided',
      if (date != null) ...[Dates.short(date), 'Kick-off ${Dates.time(date)}'],
    ].join(' · ');
    final organizer = outing.isOrganizer
        ? 'you'
        : outing.member(outing.organizerId).name;
    final people = outing.goingIds.length;

    // The steps that apply to this outing: the current one amber, red when
    // the venue said no.
    final stages = outing.stages;
    final reached = stages.indexOf(outing.stage);
    final finished = outing.status == OutingStatus.settled;
    final timeline = MatchTimeline(
      onScoreboard: true,
      steps: [
        for (var i = 0; i < stages.length; i++)
          TimelineStep(
            stages[i].label,
            i < reached || (i == reached && finished)
                ? TimelineState.done
                : i == reached
                ? outing.status == OutingStatus.rejected
                      ? TimelineState.failed
                      : TimelineState.now
                : TimelineState.todo,
          ),
      ],
    );
    final hasBill = outing.items.isNotEmpty;

    return ColoredBox(
      color: md.scoreboard,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              info.toUpperCase(),
              semanticsLabel: info,
              style: context
                  .amountStyle(
                    13,
                    color: md.scoreboardMuted,
                    weight: FontWeight.w600,
                  )
                  .copyWith(letterSpacing: 13 * .06),
            ),
            const SizedBox(height: 6),
            Semantics(
              header: true,
              child: Text(
                outing.name.toUpperCase(),
                semanticsLabel: outing.name,
                style: context
                    .amountStyle(
                      outing.name.length > 16 ? 38 : 50,
                      color: md.onScoreboard,
                    )
                    .copyWith(height: .95),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Organised by $organizer · $people going',
              style: context.text.bodyMedium?.copyWith(
                color: md.scoreboardMuted,
              ),
            ),
            const SizedBox(height: 14),
            if (hasBill)
              Semantics(
                button: true,
                hint: 'Opens the bill',
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => Navigator.pushNamed(
                    context,
                    Routes.bill,
                    arguments: outing.id,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: timeline,
                  ),
                ),
              )
            else
              timeline,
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
    final unanswered = outing.unansweredCount;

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

    if (outing.status == OutingStatus.cancelled) {
      hint = 'This outing was cancelled.';
      showBillButton = false;
    } else if (outing.declined) {
      hint = 'You turned this invite down.';
      showBillButton = false;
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
          // The step finishes by itself once everyone invited has ordered.
          // When everyone going has, the organizer can also close it on
          // purpose (friends who haven't answered can't block it forever).
          final everyoneGoingOrdered = outing.goingIds.every(
            outing.hasConfirmedOrder,
          );
          if (outing.isOrganizer && everyoneGoingOrdered) {
            secondLabel = 'Close orders';
            secondIcon = Icons.check;
            onSecond = () => _closeOrders(context, actions);
            if (unanswered > 0) hint = _unansweredHint(unanswered);
          } else if (everyoneGoingOrdered) {
            // Live, friends who haven't answered the invite hold the step
            // up until the organizer closes the orders.
            hint =
                'Everyone going has ordered. Waiting for '
                '${outing.member(outing.organizerId).name} to close the '
                'orders.';
          }
        case OutingStage.deposits:
          final missing = outing.goingIds
              .where((id) => !outing.hasPaidDeposit(id))
              .length;
          final organizer = outing.member(outing.organizerId).name;
          if (outing.hasPendingDeposit(me)) {
            hint =
                'You sent it by InstaPay. Waiting for ${outing.venueName} '
                'to confirm.';
          } else if (!outing.hasPaidDeposit(me)) {
            // First "Card or InstaPay?" (#29). Live, a card payment is made
            // on Paymob's page; the outing shows it paid once Paymob has
            // told the backend. Without card payments InstaPay still works
            // (the venue confirms it), and the sheet greys out Card.
            final payments = context.watch<PaymentsProvider>();
            final waiting = payments.isWaiting(outing.id, deposit: true);
            final paying = payments.isPaying(outing.id);
            if (waiting) {
              hint =
                  'Finish paying on the card page. This shows "Paid" by '
                  'itself.';
              // Closed the card page without paying: choose again.
              secondLabel = 'Cancel';
              secondIcon = Icons.close;
              onSecond = () => payments.stopWaiting(outing.id, deposit: true);
            }
            label = waiting
                ? 'Waiting for the payment…'
                : paying
                ? 'Opening the card page…'
                : outing.paysInFull
                ? 'Pay my share now'
                : 'Pay my deposit';
            onPressed = waiting || paying ? null : () => _payDeposit(context);
          } else if (outing.isOrganizer && missing == 0) {
            // The venue has already accepted. Live, the last deposit
            // normally books the place by itself; this books it when friends
            // haven't answered the invite yet, or when moving on failed.
            label = 'Confirm booking';
            if (unanswered > 0) hint = _unansweredHint(unanswered);
            onPressed = () {
              actions.confirmBooking(outing.id);
              _snack(context, '${outing.venueName} is booked.');
            };
          } else if (missing > 0) {
            hint =
                '${outing.paysInFull ? 'You have paid' : 'Your deposit is paid'}'
                '. Waiting for $missing more '
                '${missing == 1 ? 'person' : 'people'}.';
          } else if (unanswered > 0) {
            hint =
                'Everyone going has paid. Waiting for $organizer to confirm '
                'the booking.';
          } else {
            hint = 'Everyone paid. Booking ${outing.venueName}.';
          }
        case OutingStage.request:
        case OutingStage.booked:
        case OutingStage.bill:
          if (outing.status == OutingStatus.pendingVenue) {
            hint = 'Waiting for ${outing.venueName} to accept the booking.';
          } else if (outing.status == OutingStatus.rejected) {
            hint = outing.isOrganizer
                ? 'Ask ${outing.venueName} again, or cancel the outing.'
                : '${outing.member(outing.organizerId).name} will sort out '
                      'the booking.';
          } else if (outing.status == OutingStatus.confirmed &&
              outing.isGoing &&
              (outing.venue?.hasMenu ?? false)) {
            // Ordering at the table: more dishes join the bill until it is
            // closed. "View bill" stays beside it once there is a bill.
            label = 'Add to the bill';
            onPressed = () =>
                Navigator.pushNamed(context, Routes.menu, arguments: outing.id);
          } else if (hasBill) {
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

    final md = context.matchDay;
    // Money moves on amber, every other next step on green.
    final money = label != null && label.startsWith('Pay ');
    const buttonPadding = EdgeInsets.symmetric(horizontal: 12);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(top: BorderSide(color: md.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hint != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    hint,
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium?.copyWith(color: md.muted),
                  ),
                ),
              if (label != null || secondLabel != null)
                Row(
                  children: [
                    if (secondLabel != null)
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            padding: buttonPadding,
                          ),
                          onPressed: onSecond,
                          icon: Icon(secondIcon),
                          label: Text(secondLabel),
                        ),
                      ),
                    if (secondLabel != null && label != null)
                      const SizedBox(width: 12),
                    if (label != null)
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            padding: buttonPadding,
                            backgroundColor: money ? md.amber : null,
                            foregroundColor: money ? MatchDayColors.ink : null,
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

  static String _unansweredHint(int unanswered) => unanswered == 1
      ? '1 friend hasn\'t answered the invite yet.'
      : '$unanswered friends haven\'t answered the invite yet.';

  Future<void> _closeOrders(
    BuildContext context,
    OutingsProvider actions,
  ) async {
    final unanswered = outing.unansweredCount;
    final ok = await showConfirmSheet(
      context,
      title: 'Close orders?',
      lines: const [],
      note: unanswered > 0
          ? 'Everyone going has ordered. Friends who haven\'t answered the '
                'invite yet can\'t order ahead after this.'
          : 'Everyone going has ordered. The outing moves to the next step.',
      confirmLabel: 'Close orders',
    );
    if (!ok || !context.mounted) return;
    actions.closeOrders(outing.id);
    _snack(context, 'Orders are closed.');
  }

  /// Change #29: first "Card or InstaPay?" (no cash: the venue wants it
  /// before the booking), then the matching step.
  Future<void> _payDeposit(BuildContext context) async {
    final live = context.read<OutingsProvider>().isLive;
    final payments = context.read<PaymentsProvider>();
    // The fixed deposit, or the whole pre-order share at a venue that
    // takes full payment (#28).
    final full = outing.paysInFull;
    final amount = outing.prepaymentOf(outing.currentUserId);
    final due = amount.format();
    final method = await showPayMethodSheet(
      context,
      title: full
          ? 'How do you want to pay your share?'
          : 'How do you want '
                'to pay your deposit?',
      amount: amount,
      allowCash: false,
      cardAvailable: payments.onlineAvailable,
    );
    if (method == null || !context.mounted) return;
    if (method == PaymentMethod.instapay) {
      final venueId = outing.venueId;
      final venue = venueId == null
          ? null
          : context.read<VenuesProvider?>()?.tryById(venueId);
      final sent = await showInstapaySheet(
        context,
        title: full
            ? 'Pay your share by InstaPay'
            : 'Pay your deposit by '
                  'InstaPay',
        amount: amount,
        address: venue?.instapay ?? outing.venue?.instapay,
        note:
            'It shows "InstaPay pending" until ${outing.venueName} confirms '
            'the transfer.',
      );
      if (!sent || !context.mounted) return;
      payments.sendDepositByInstapay(outing.id);
      _snack(
        context,
        '${outing.venueName} will confirm your InstaPay transfer.',
      );
      return;
    }
    final ok = await showConfirmSheet(
      context,
      title: full ? 'Pay your share now?' : 'Pay your deposit?',
      lines: [(full ? 'Your pre-order share' : 'Deposit', due)],
      note:
          (full
              ? 'Your items, your part of shared items, service and VAT. '
                    'At the end only extras are left to pay. '
              : 'It comes off your share when the bill arrives. ') +
          (live
              ? "Opens Paymob's card page. Test mode: use a test card, no "
                    'real money moves.'
              : 'Demo payment: no real money moves.'),
      confirmLabel: 'Pay $due',
    );
    if (!ok || !context.mounted) return;
    try {
      await payments.payDeposit(outing.id);
    } on BackendException catch (e) {
      if (context.mounted) _snack(context, e.message);
      return;
    }
    if (!context.mounted) return;
    if (payments.isWaiting(outing.id, deposit: true)) return;
    _snack(context, '${full ? 'Paid' : 'Deposit paid'}: $due.');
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
