import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../logic/dates.dart';
import '../../logic/money.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../services/fake_data.dart';
import '../../services/services.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/live_outing.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/status_chip.dart';
import '../../logic/split.dart';

/// One booking as the venue sees it: the request to accept or turn down,
/// what to cook, deposits, and payments.
class BookingDetailScreen extends StatelessWidget {
  const BookingDetailScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // The outing id comes in as the route's arguments (see router.dart).
    final outingId = ModalRoute.of(context)!.settings.arguments! as String;
    // Built only while the booking is loaded (a spinner, or "no longer
    // available", otherwise).
    return LiveOuting(
      outingId: outingId,
      title: 'Booking',
      builder: (context) => _page(context, outingId),
    );
  }

  Widget _page(BuildContext context, String outingId) {
    final outing = context.watch<OutingsProvider>().byId(outingId);
    final date = outing.date;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(outing.name),
            Text(
              [
                date == null
                    ? 'Date to be decided'
                    : Dates.weekdayAndTime(date),
                '${outing.goingIds.length} people',
                ?outing.tableLabel,
              ].join(' · '),
              style: context.text.bodySmall,
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          if (_RequestCard.shows(outing)) ...[
            _RequestCard(outing: outing),
            const SizedBox(height: AppSpacing.cardGap),
          ],
          // Mobiles only once the venue has accepted the booking, and only
          // while it is on (the rules allow no more, #31).
          if (_GuestsCard.shows(outing)) ...[
            _GuestsCard(outing: outing),
            const SizedBox(height: AppSpacing.cardGap),
          ],
          _KitchenCard(outing: outing),
          const SizedBox(height: AppSpacing.cardGap),
          if (outing.likelyVenue.paysBefore) ...[
            _DepositsCard(outing: outing),
            const SizedBox(height: AppSpacing.cardGap),
          ],
          _PaymentsCard(outing: outing),
        ],
      ),
    );
  }
}

/// The booking handshake: a request waiting for the venue (Accept with an
/// optional table, or Reject with a reason), or what became of it.
class _RequestCard extends StatefulWidget {
  const _RequestCard({required this.outing});

  final Outing outing;

  static bool shows(Outing o) => switch (o.status) {
    OutingStatus.pendingVenue ||
    OutingStatus.rejected ||
    OutingStatus.cancelled => true,
    _ => false,
  };

  @override
  State<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends State<_RequestCard> {
  /// True while the answer is being saved.
  var _busy = false;

  Future<void> _accept() async {
    final table = await _showTextSheet(
      context,
      title: 'Accept the booking?',
      note: 'The group sees the table on their outing.',
      label: 'Table (optional)',
      hint: 'e.g. table 7',
      maxLength: 20,
      required: false,
      confirmLabel: 'Accept booking',
    );
    if (table == null || !mounted) return;
    await _answer(
      (outings) => outings.acceptBooking(widget.outing.id, tableLabel: table),
      'Booking accepted.',
    );
  }

  Future<void> _reject() async {
    final reason = await _showTextSheet(
      context,
      title: 'Turn the booking down?',
      note: 'The group sees your reason, so they can change the plan.',
      label: 'Reason',
      hint: 'e.g. We are fully booked that night',
      maxLength: 120,
      required: true,
      confirmLabel: 'Turn down',
    );
    if (reason == null || !mounted) return;
    await _answer(
      (outings) => outings.rejectBooking(widget.outing.id, reason),
      'Booking turned down.',
    );
  }

  /// Saves the answer with a busy state. A failure is shown by the app's
  /// error SnackBar (the provider's lastError).
  Future<void> _answer(
    Future<bool> Function(OutingsProvider outings) send,
    String done,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final outings = context.read<OutingsProvider>();
    setState(() => _busy = true);
    final saved = await send(outings);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!saved) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(done)));
  }

  @override
  Widget build(BuildContext context) {
    final outing = widget.outing;
    final organizer = outing.nameOf(outing.organizerId);
    final muted = context.text.bodyMedium?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    const buttonSize = Size.fromHeight(AppSizes.buttonHeight);

    final (
      String title,
      ChipStatus chip,
      List<Widget> body,
    ) = switch (outing.status) {
      OutingStatus.rejected => (
        'You turned this booking down',
        ChipStatus.notAccepted,
        [
          if (outing.rejectReason case final reason?)
            Text('Your reason: $reason', style: context.text.bodyMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '$organizer can change the plan and ask you again.',
            style: muted,
          ),
        ],
      ),
      OutingStatus.cancelled => (
        'This outing was cancelled',
        ChipStatus.cancelled,
        [Text('$organizer cancelled it. Nothing to do.', style: muted)],
      ),
      _ => (
        'Booking request',
        ChipStatus.waiting,
        [
          Text(
            '$organizer asks for a table for ${outing.goingIds.length}. '
            'Accept it, or turn it down with a reason the group will see.',
            style: muted,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: buttonSize),
                  onPressed: _busy ? null : _reject,
                  child: const Text('Reject'),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: buttonSize),
                  onPressed: _busy ? null : _accept,
                  child: _busy
                      ? SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: context.colors.onSurfaceVariant,
                            semanticsLabel: 'Saving',
                          ),
                        )
                      : const Text('Accept'),
                ),
              ),
            ],
          ),
        ],
      ),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: context.text.titleMedium)),
                const SizedBox(width: AppSpacing.sm),
                StatusChip(chip),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            ...body,
          ],
        ),
      ),
    );
  }
}

/// A sheet with one text field. Returns the trimmed text when confirmed
/// (empty when the field is optional and left blank), or null.
Future<String?> _showTextSheet(
  BuildContext context, {
  required String title,
  required String note,
  required String label,
  required String hint,
  required int maxLength,
  required bool required,
  required String confirmLabel,
}) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _TextSheet(
      title: title,
      note: note,
      label: label,
      hint: hint,
      maxLength: maxLength,
      required: required,
      confirmLabel: confirmLabel,
    ),
  );
}

class _TextSheet extends StatefulWidget {
  const _TextSheet({
    required this.title,
    required this.note,
    required this.label,
    required this.hint,
    required this.maxLength,
    required this.required,
    required this.confirmLabel,
  });

  final String title;
  final String note;
  final String label;
  final String hint;
  final int maxLength;
  final bool required;
  final String confirmLabel;

  @override
  State<_TextSheet> createState() => _TextSheetState();
}

class _TextSheetState extends State<_TextSheet> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = _text.text.trim();
    final canConfirm = !widget.required || value.isNotEmpty;
    const buttonSize = Size.fromHeight(AppSizes.buttonHeight);

    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.screen,
            0,
            AppSpacing.screen,
            AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: context.text.titleLarge),
              const SizedBox(height: AppSpacing.xs),
              Text(widget.note, style: context.text.bodySmall),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                controller: _text,
                autofocus: true,
                maxLength: widget.maxLength,
                minLines: widget.required ? 2 : 1,
                maxLines: widget.required ? 4 : 1,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: widget.label,
                  hintText: widget.hint,
                  helperText: widget.required ? 'Required' : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: buttonSize),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(minimumSize: buttonSize),
                      onPressed: canConfirm
                          ? () => Navigator.pop(context, value)
                          : null,
                      child: Text(widget.confirmLabel),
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
}

class _Section extends StatelessWidget {
  const _Section({required this.title, this.trailing, required this.children});

  final String title;
  final String? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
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
                  Text(trailing!, style: context.text.bodySmall),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Opens a `tel:` link in the phone's dialer. Tests swap in a fake.
@visibleForTesting
Future<bool> Function(Uri url) dialNumber = launchUrl;

/// Who is coming, each with their mobile and a **Call** button that opens
/// the phone's dialer (change #31), e.g. to call someone who is late.
///
/// Live, the mobiles are read once per member ([UsersApi.guestPhone]); in
/// the demo they come from [FakeData.phones].
class _GuestsCard extends StatefulWidget {
  const _GuestsCard({required this.outing});

  final Outing outing;

  static bool shows(Outing o) => switch (o.status) {
    OutingStatus.deposits ||
    OutingStatus.confirmed ||
    OutingStatus.billClosed => true,
    _ => false,
  };

  @override
  State<_GuestsCard> createState() => _GuestsCardState();
}

class _GuestsCardState extends State<_GuestsCard> {
  /// Mobiles read so far, by member id (null: they have none, or it
  /// couldn't be read).
  final _phones = <String, String?>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadPhones();
  }

  @override
  void didUpdateWidget(_GuestsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loadPhones();
  }

  /// Reads the mobile of every member not read yet (new members too).
  void _loadPhones() {
    final users = context.read<Services?>()?.users;
    final venueId = widget.outing.venueId;
    for (final m in widget.outing.goingMembers) {
      if (_phones.containsKey(m.id)) continue;
      if (users == null || venueId == null) {
        _phones[m.id] = FakeData.phones[m.id];
        continue;
      }
      _phones[m.id] = null;
      users
          .guestPhone(venueId: venueId, outingId: widget.outing.id, uid: m.id)
          .then((phone) {
            if (mounted && phone != null) {
              setState(() => _phones[m.id] = phone);
            }
          })
          .catchError((Object e) {
            debugPrint('Reading the mobile of ${m.id} failed: $e');
          });
    }
  }

  @override
  Widget build(BuildContext context) {
    final outing = widget.outing;
    return _Section(
      title: 'Guests',
      trailing: '${outing.goingMembers.length} people',
      children: [
        for (final m in outing.goingMembers)
          _GuestLine(
            member: m,
            name: outing.nameOf(m.id),
            phone: _phones[m.id],
          ),
      ],
    );
  }
}

/// A guest's name and mobile, with **Call** (no button without a mobile).
class _GuestLine extends StatelessWidget {
  const _GuestLine({
    required this.member,
    required this.name,
    required this.phone,
  });

  final Member member;
  final String name;
  final String? phone;

  /// Opens the dialer with [phone]; says so when there is no phone app.
  static Future<void> _call(BuildContext context, String phone) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await dialNumber(Uri(scheme: 'tel', path: phone));
    } on Exception {
      opened = false;
    }
    if (opened) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text("Couldn't open the phone app. Call $phone.")),
      );
  }

  @override
  Widget build(BuildContext context) {
    final phone = this.phone;
    return _PersonLine(
      member: member,
      name: name,
      subtitle: phone ?? 'No mobile number',
      trailing: phone == null
          ? null
          : TextButton.icon(
              style: TextButton.styleFrom(
                minimumSize: const Size(
                  AppSizes.minTouchTarget,
                  AppSizes.minTouchTarget,
                ),
              ),
              onPressed: () => _call(context, phone),
              icon: const Icon(Icons.call_outlined),
              label: Text('Call', semanticsLabel: 'Call $name'),
            ),
    );
  }
}

/// The live orders board: one row per order line, with a "Served" switch
/// the kitchen flips as the food goes out, and the total at the bottom.
class _KitchenCard extends StatelessWidget {
  const _KitchenCard({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final venue = outing.venue!;
    final lines = outing.orderLines;
    final remaining = outing.remainingToServe;
    final ordered = outing.ordersConfirmedCount;
    final people = outing.goingIds.length;
    final muted = context.text.bodyMedium?.copyWith(
      color: context.colors.onSurfaceVariant,
    );

    return _Section(
      title: 'Kitchen order',
      trailing: '$ordered of $people ordered',
      children: [
        if (lines.isEmpty)
          Text('Nothing ordered yet.', style: muted)
        else ...[
          Text(
            remaining == 0
                ? 'Everything is served.'
                : '$remaining of ${lines.length} left to serve',
            style: muted,
          ),
          for (final line in lines)
            _ServedLine(
              outingId: outing.id,
              line: line,
              dish: venue.menuItem(line.dishId).name,
              who: line.shared
                  ? 'Shared · added by ${outing.nameOf(line.ownerId)}'
                  : outing.nameOf(line.ownerId),
              served: outing.served.contains(line.key),
            ),
          const Divider(height: AppSpacing.lg),
          MergeSemantics(
            child: Row(
              children: [
                Expanded(child: Text('Food and drinks', style: muted)),
                AmountText(
                  Money.sum([
                    for (final line in lines)
                      venue.menuItem(line.dishId).price * line.quantity,
                  ]),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
      ],
    );
  }
}

/// One order line: "2 × Mixed grill", who it is for, and the switch.
/// Tapping anywhere on the row flips it.
class _ServedLine extends StatelessWidget {
  const _ServedLine({
    required this.outingId,
    required this.line,
    required this.dish,
    required this.who,
    required this.served,
  });

  final String outingId;
  final OrderLine line;
  final String dish;
  final String who;
  final bool served;

  @override
  Widget build(BuildContext context) {
    void toggle(bool value) =>
        context.read<OutingsProvider>().markServed(outingId, line.key, value);

    return MergeSemantics(
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: SizedBox(
          width: 36,
          child: Text('${line.quantity} ×', style: context.amountStyle(15)),
        ),
        minLeadingWidth: 36,
        title: Text(dish),
        subtitle: Text(who),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Served', style: context.text.bodyMedium),
            Switch(value: served, onChanged: toggle),
          ],
        ),
        onTap: () => toggle(!served),
      ),
    );
  }
}

class _DepositsCard extends StatelessWidget {
  const _DepositsCard({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final app = context.appColors;
    return _Section(
      // At a venue that takes full payment, everyone pays their whole
      // pre-order share before the booking (#28).
      title: outing.paysInFull ? 'Paid before' : 'Deposits',
      trailing:
          '${outing.depositsCollected.format()} of '
          '${outing.depositsTotal.format()}',
      children: [
        for (final m in outing.goingMembers)
          _PersonLine(
            member: m,
            name: outing.nameOf(m.id),
            trailing: outing.hasPaidDeposit(m.id)
                ? Text(
                    'Paid',
                    style: context.text.bodyMedium?.copyWith(
                      color: app.success,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                : outing.hasPendingDeposit(m.id)
                // Sent by InstaPay (#29): the venue confirms it.
                ? FilledButton.tonal(
                    onPressed: () => _confirmDeposit(context, m.id),
                    child: Text(
                      'Confirm InstaPay',
                      semanticsLabel:
                          'Confirm the InstaPay deposit from '
                          '${outing.nameOf(m.id)}',
                    ),
                  )
                : Text(
                    'Due · ${outing.prepaymentOf(m.id).format()}',
                    style: context.text.bodyMedium?.copyWith(
                      color: app.warning,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
      ],
    );
  }

  /// Asks whether the InstaPay deposit from [memberId] has arrived. Yes: it
  /// counts as paid, and after the last one the outing is booked. Not
  /// received: it is no longer pending, so they can pay again.
  Future<void> _confirmDeposit(BuildContext context, String memberId) async {
    final name = outing.nameOf(memberId);
    final received = await showChoiceSheet(
      context,
      title: 'InstaPay from $name received?',
      lines: [('Amount', outing.prepaymentOf(memberId).format())],
      note:
          "Yes: $name's deposit counts as paid. Not received: $name is "
          'asked to pay again.',
      confirmLabel: 'Yes, received',
      cancelLabel: 'Not received',
    );
    if (received == null || !context.mounted) return;
    final outings = context.read<OutingsProvider>();
    final messenger = ScaffoldMessenger.of(context);
    if (!received) {
      outings.rejectDeposit(outing.id, memberId);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('$name is asked to pay the deposit again.')),
        );
      return;
    }
    await outings.confirmDeposit(outing.id, memberId);
    final now = outings.tryById(outing.id);
    if (now == null || !now.hasPaidDeposit(memberId)) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            now.status == OutingStatus.confirmed
                ? "$name's InstaPay is confirmed. The outing is booked."
                : "$name's InstaPay is confirmed.",
          ),
        ),
      );
  }
}

/// Who has paid their share, and a button to confirm cash.
class _PaymentsCard extends StatelessWidget {
  const _PaymentsCard({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final outings = context.watch<OutingsProvider>();
    // The closed bill's shares once there is one, else the split so far.
    final shares = outing.shares;
    final leftToPay =
        outing.closedBill?.leftToPay ?? splitBill(outing.bill).leftToPay;
    // Live, cash is confirmed only once the bill is closed.
    final canConfirmCash = outings.paymentsOpen(outing);
    final app = context.appColors;
    final paidSoFar = Money.sum([
      for (final s in shares)
        if (outing.statusOf(s.personId).isSettled) s.toPay,
    ]);
    // Normally settled with the last cash; this is the retry if that failed.
    final canSettle =
        outings.isLive &&
        outing.status == OutingStatus.billClosed &&
        outing.everyonePaid;

    TextStyle? colored(Color c) => context.text.bodyMedium?.copyWith(
      color: c,
      fontWeight: FontWeight.w600,
    );

    return _Section(
      title: 'Payments',
      trailing: '${paidSoFar.format()} of ${leftToPay.format()} received',
      children: [
        for (final share in shares)
          _PersonLine(
            member: outing.member(share.personId),
            name: outing.nameOf(share.personId),
            subtitle: share.isException
                ? '${outing.exceptionReasons[share.personId] ?? 'Exception'}'
                      ' · pays 0'
                : share.toPay.format(),
            trailing: share.isException
                ? null
                : switch (outing.statusOf(share.personId)) {
                    PaymentStatus.notPaid => Text(
                      'Not paid',
                      style: colored(app.warning),
                    ),
                    PaymentStatus.paidOnline => Text(
                      'Paid by card',
                      style: colored(app.success),
                    ),
                    PaymentStatus.paidCash => Text(
                      'Paid in cash',
                      style: colored(app.success),
                    ),
                    PaymentStatus.paidInstapay => Text(
                      'Paid by InstaPay',
                      style: colored(app.success),
                    ),
                    PaymentStatus.cashPending when !canConfirmCash => Text(
                      'Cash pending',
                      style: colored(app.warning),
                    ),
                    PaymentStatus.instapayPending when !canConfirmCash => Text(
                      'InstaPay pending',
                      style: colored(app.warning),
                    ),
                    PaymentStatus.cashPending => FilledButton.tonal(
                      onPressed: () =>
                          _confirmCash(context, share.personId, share.toPay),
                      child: Text(
                        'Confirm cash',
                        semanticsLabel:
                            'Confirm cash from ${outing.nameOf(share.personId)}',
                      ),
                    ),
                    // InstaPay is confirmed like cash, with its own label.
                    PaymentStatus.instapayPending => FilledButton.tonal(
                      onPressed: () => _confirmCash(
                        context,
                        share.personId,
                        share.toPay,
                        instapay: true,
                      ),
                      child: Text(
                        'Confirm InstaPay',
                        semanticsLabel:
                            'Confirm InstaPay from ${outing.nameOf(share.personId)}',
                      ),
                    ),
                  },
          ),
        if (outing.status == OutingStatus.settled)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Row(
              children: [
                Icon(Icons.check_circle_outline, color: app.success),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Everyone has paid. Settled.',
                    style: colored(app.success),
                  ),
                ),
              ],
            ),
          ),
        if (canSettle)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () => outings.settle(outing.id),
              child: const Text('Mark as settled'),
            ),
          ),
      ],
    );
  }

  /// The cash (or, when [instapay], the InstaPay transfer) from [memberId]
  /// has arrived.
  Future<void> _confirmCash(
    BuildContext context,
    String memberId,
    Money amount, {
    bool instapay = false,
  }) async {
    final name = outing.nameOf(memberId);
    final what = instapay ? 'InstaPay transfer' : 'cash';
    final payment = instapay ? 'InstaPay transfer' : 'cash payment';
    final ok = await showConfirmSheet(
      context,
      title: instapay
          ? 'InstaPay from $name received?'
          : 'Cash from $name received?',
      lines: [('Amount', amount.format())],
      note:
          '$name\'s status changes to '
          '"${instapay ? 'Paid by InstaPay' : 'Paid in cash'}" for everyone.',
      confirmLabel: 'Yes, received',
    );
    if (!ok || !context.mounted) return;
    final outings = context.read<OutingsProvider>();
    final messenger = ScaffoldMessenger.of(context);
    await outings.confirmCash(outing.id, memberId);
    final now = outings.tryById(outing.id);
    if (now == null || !now.statusOf(memberId).isSettled) {
      return; // Not saved: the error is shown instead.
    }
    final settled = now.status == OutingStatus.settled;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            settled
                ? '$name\'s $what is confirmed. Everyone has paid.'
                : '$name\'s $payment is confirmed.',
          ),
        ),
      );
  }
}

class _PersonLine extends StatelessWidget {
  const _PersonLine({
    required this.member,
    required this.name,
    this.subtitle,
    this.trailing,
  });

  final Member member;
  final String name;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: PersonAvatar(name: member.name, colorIndex: member.colorIndex),
      title: Text(name),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: trailing,
    );
  }
}
