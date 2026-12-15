import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../logic/dates.dart';
import '../../logic/money.dart';
import '../../logic/split.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../services/fake_data.dart';
import '../../services/services.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/dashed_line.dart';
import '../../widgets/flip_digits.dart';
import '../../widgets/live_outing.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/receipt.dart';
import '../../widgets/scoreboard_panel.dart';
import '../../widgets/status_chip.dart';
import 'my_venue.dart';

/// One booking as the venue sees it: the request to accept or turn down,
/// who is coming, what to cook, deposits, and payments.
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

    final Widget page;
    if (outing.status == OutingStatus.pendingVenue) {
      page = _RequestView(outing: outing);
    } else {
      final answered =
          outing.status == OutingStatus.rejected ||
          outing.status == OutingStatus.cancelled;
      page = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(outing: outing),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, AppSpacing.xl),
              children: [
                if (answered) ...[
                  _AnswerCard(outing: outing),
                  const SizedBox(height: AppSpacing.md),
                ],
                _KitchenTicket(outing: outing),
                const SizedBox(height: AppSpacing.lg),
                if (outing.likelyVenue.paysBefore) ...[
                  _DepositsCard(outing: outing),
                  const SizedBox(height: AppSpacing.lg),
                ],
                _PaymentsCard(outing: outing),
              ],
            ),
          ),
        ],
      );
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(body: page),
    );
  }
}

/// The navy header: back, the status, the outing's name, and either the
/// request's numbers or the date line with the guests to call.
class _Header extends StatelessWidget {
  const _Header({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final date = outing.date;
    final people = outing.goingIds.length;
    final isRequest = outing.status == OutingStatus.pendingVenue;
    final title = [outing.name, ?outing.tableLabel].join(' · ');
    final when = [
      date == null ? 'Date to be decided' : Dates.short(date),
      if (date != null) Dates.time(date),
      '$people people',
    ].join(' · ');
    final muted = context.text.bodyMedium?.copyWith(color: md.scoreboardMuted);
    final createdAt = outing.createdAt;

    return Container(
      color: md.scoreboard,
      child: SafeArea(
        bottom: false,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: md.onScoreboard),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 16, 0),
                child: Row(
                  children: [
                    BackButton(color: md.onScoreboard),
                    const Spacer(),
                    isRequest
                        ? const VenueTag(
                            'New request',
                            tone: VenueTone.amber,
                            icon: Icons.fiber_new_outlined,
                          )
                        : StatusChip(
                            ChipStatus.forOuting(outing.status),
                            onScoreboard: true,
                          ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    VenueTitle(
                      title,
                      size: isRequest ? 44 : 26,
                      color: md.onScoreboard,
                    ),
                    const SizedBox(height: 6),
                    if (isRequest)
                      Text(
                        [
                          'From ${outing.nameOf(outing.organizerId)}',
                          if (createdAt != null) Dates.time(createdAt),
                        ].join(' · '),
                        style: muted,
                      )
                    else
                      Text(
                        when.toUpperCase(),
                        semanticsLabel: when,
                        style: context.amountStyle(
                          13,
                          weight: FontWeight.w600,
                          color: md.scoreboardMuted,
                        ),
                      ),
                  ],
                ),
              ),
              if (isRequest) ...[
                const SizedBox(height: 10),
                VenueKpiStrip(
                  cells: [
                    (
                      date == null ? 'Date' : Dates.short(date),
                      date == null ? 'TBD' : Dates.time(date),
                      true,
                    ),
                    ('People', '$people', false),
                    (
                      'Ordered',
                      '${outing.ordersConfirmedCount}/$people',
                      false,
                    ),
                  ],
                ),
              ] else if (_GuestsGrid.shows(outing))
                // Mobiles only once the venue has accepted the booking, and
                // only while it is on (the rules allow no more, #31).
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: _GuestsGrid(outing: outing),
                )
              else
                const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// A request waiting for the venue: what is pre-ordered so far, a table
/// label, and Reject / Accept booking at the bottom.
class _RequestView extends StatefulWidget {
  const _RequestView({required this.outing});

  final Outing outing;

  @override
  State<_RequestView> createState() => _RequestViewState();
}

class _RequestViewState extends State<_RequestView> {
  final _table = TextEditingController();

  /// True while the answer is being saved.
  var _busy = false;

  @override
  void dispose() {
    _table.dispose();
    super.dispose();
  }

  Future<void> _accept() async {
    final table = _table.text.trim();
    await _answer(
      (outings) => outings.acceptBooking(widget.outing.id, tableLabel: table),
      'Booking accepted.',
    );
  }

  Future<void> _reject() async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _RejectSheet(outing: widget.outing),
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
    final venue = outing.likelyVenue;
    final then = outing.paysInFull
        ? ' Then each pays their share of the pre-order.'
        : venue.needsDeposit
        ? ' Then each pays the ${outing.depositAmount.format()} deposit.'
        : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(outing: outing),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            children: [
              _PreordersCard(outing: outing),
              const SizedBox(height: AppSpacing.md),
              VenueBanner(
                icon: Icons.lock_outline,
                text: "Guests' mobile numbers show after you accept.$then",
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _table,
                maxLength: 20,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Table label · optional',
                  hintText: 'e.g. T3 · garden',
                  prefixIcon: Icon(Icons.table_restaurant_outlined),
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.colors.error,
                      side: BorderSide(color: context.colors.error, width: 1.5),
                    ),
                    onPressed: _busy ? null : _reject,
                    child: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: FilledButton(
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
                        : const Text('Accept booking'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// What the group has pre-ordered so far, by dish, with the rough total.
class _PreordersCard extends StatelessWidget {
  const _PreordersCard({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final venue = outing.likelyVenue;
    // Quantity per dish, in the order they were first ordered.
    final quantities = <String, int>{};
    for (final line in outing.orderLines) {
      quantities[line.dishId] = (quantities[line.dishId] ?? 0) + line.quantity;
    }
    final amounts = {
      for (final MapEntry(key: id, value: qty) in quantities.entries)
        id: venue.menuItem(id).price * qty,
    };
    final total = Money.sum(amounts.values);
    final rowStyle = context.amountStyle(16, weight: FontWeight.w500);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MergeSemantics(
              child: Row(
                children: [
                  const Expanded(child: VenueOverline('Pre-orders so far')),
                  if (quantities.isNotEmpty)
                    Text(
                      '≈ ${total.format()}',
                      style: context.amountStyle(17, weight: FontWeight.w600),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            if (quantities.isEmpty)
              Text(
                'Nothing ordered yet.',
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            for (final MapEntry(key: id, value: qty) in quantities.entries)
              MergeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '$qty× ${venue.menuItem(id).name}',
                          style: rowStyle,
                        ),
                      ),
                      Text(amounts[id]!.formatNumber(), style: rowStyle),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Reject with a reason: quick reasons that fill the text, the text the
/// group will see, and Keep it / Reject booking. Pops the trimmed reason.
class _RejectSheet extends StatefulWidget {
  const _RejectSheet({required this.outing});

  final Outing outing;

  @override
  State<_RejectSheet> createState() => _RejectSheetState();
}

class _RejectSheetState extends State<_RejectSheet> {
  static const _maxLength = 120;
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// The quick reasons, each with the sentence it writes.
  List<(String, String)> get _quick {
    final date = widget.outing.date;
    final when = date == null
        ? ''
        : ' at ${Dates.time(date)} on ${Dates.short(date)}';
    return [
      ('Fully booked', "We're fully booked$when."),
      (
        'Group too big',
        "We can't seat a group of ${widget.outing.goingIds.length}.",
      ),
      ('Kitchen closes early', 'Our kitchen closes before then.'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final value = _text.text.trim();
    final md = context.matchDay;

    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              VenueTitle('Reject ${widget.outing.name}?', size: 30),
              const SizedBox(height: 4),
              Text(
                'The group sees your reason exactly as written. Nothing has '
                'been charged.',
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  for (final (label, sentence) in _quick)
                    _QuickReason(
                      label: label,
                      selected: value == sentence,
                      onTap: () => setState(() {
                        _text.text = sentence;
                        _text.selection = TextSelection.collapsed(
                          offset: sentence.length,
                        );
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _text,
                autofocus: true,
                maxLength: _maxLength,
                minLines: 3,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Reason for the group',
                  hintText: 'e.g. We are fully booked that night',
                  helperText: 'Required',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.schedule,
                    size: 16,
                    color: context.colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Requests outside your working hours are rejected for '
                      'you automatically.',
                      style: context.text.bodySmall?.copyWith(
                        fontSize: 12,
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Keep it'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: md.err,
                        foregroundColor: context.colors.onError,
                      ),
                      onPressed: value.isEmpty
                          ? null
                          : () => Navigator.pop(context, value),
                      child: const Text('Reject booking'),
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

/// A quick reason chip in the reject sheet (the design's `.fc`), with a
/// check when its sentence is the reason.
class _QuickReason extends StatelessWidget {
  const _QuickReason({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final color = selected ? md.amber : context.colors.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: 48,
          child: Center(
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: selected
                    ? md.scoreboard
                    : context.colors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selected ? md.scoreboard : md.line,
                  width: 1.5,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    Icon(Icons.check, size: 20, color: color),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label.toUpperCase(),
                    style: context.amountStyle(
                      14,
                      weight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What became of a request: turned down (with the reason) or cancelled.
class _AnswerCard extends StatelessWidget {
  const _AnswerCard({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final organizer = outing.nameOf(outing.organizerId);
    final muted = context.text.bodyMedium?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    final rejected = outing.status == OutingStatus.rejected;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              rejected
                  ? 'You turned this booking down'
                  : 'This outing was cancelled',
              style: context.text.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            if (rejected) ...[
              if (outing.rejectReason case final reason?)
                Text('Your reason: $reason', style: context.text.bodyLarge),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '$organizer can change the plan and ask you again.',
                style: muted,
              ),
            ] else
              Text('$organizer cancelled it. Nothing to do.', style: muted),
          ],
        ),
      ),
    );
  }
}

/// Opens a `tel:` link in the phone's dialer. Tests swap in a fake.
@visibleForTesting
Future<bool> Function(Uri url) dialNumber = launchUrl;

/// Who is coming, two per row, each with their mobile and a **Call** button
/// that opens the phone's dialer (change #31), e.g. to call someone who is
/// late.
///
/// Live, the mobiles are read once per member ([UsersApi.guestPhone]); in
/// the demo they come from [FakeData.phones].
class _GuestsGrid extends StatefulWidget {
  const _GuestsGrid({required this.outing});

  final Outing outing;

  static bool shows(Outing o) => switch (o.status) {
    OutingStatus.deposits ||
    OutingStatus.confirmed ||
    OutingStatus.billClosed => true,
    _ => false,
  };

  @override
  State<_GuestsGrid> createState() => _GuestsGridState();
}

class _GuestsGridState extends State<_GuestsGrid> {
  /// Mobiles read so far, by member id (null: they have none, or it
  /// couldn't be read).
  final _phones = <String, String?>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadPhones();
  }

  @override
  void didUpdateWidget(_GuestsGrid oldWidget) {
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
    final md = context.matchDay;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VenueOverline('Guests · call on the day', color: md.scoreboardMuted),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            // Two per row on a phone, more on wider screens.
            final columns = (constraints.maxWidth / 170).floor().clamp(1, 4);
            final width = (constraints.maxWidth - 6 * (columns - 1)) / columns;
            return Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final m in outing.goingMembers)
                  SizedBox(
                    width: width,
                    child: _GuestTile(
                      member: m,
                      name: outing.nameOf(m.id),
                      phone: _phones[m.id],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// A guest's avatar, name and mobile, with **Call** (no button without a
/// mobile).
class _GuestTile extends StatelessWidget {
  const _GuestTile({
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
    final md = context.matchDay;
    final phone = this.phone;
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 4, 4),
      decoration: BoxDecoration(
        color: md.onScoreboard.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          PersonAvatar(
            name: member.name,
            colorIndex: member.colorIndex,
            size: 30,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(
                      fontSize: 12,
                      color: md.onScoreboard,
                    ),
                  ),
                  Text(
                    phone ?? 'No mobile number',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.amountStyle(
                      12,
                      weight: FontWeight.w500,
                      color: md.scoreboardMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (phone != null)
            Semantics(
              button: true,
              label: 'Call $name',
              excludeSemantics: true,
              child: IconButton(
                tooltip: 'Call $name',
                style: IconButton.styleFrom(
                  foregroundColor: md.onScoreboard,
                  backgroundColor: md.onScoreboard.withValues(alpha: .08),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => _call(context, phone),
                icon: const Icon(Icons.call_outlined, size: 20),
              ),
            ),
        ],
      ),
    );
  }
}

/// The kitchen ticket: a paper receipt with one row per order line and a
/// **Mark served** button the kitchen taps as the food goes out (tap
/// "Served" to undo), and the total at the bottom. Once the bill is closed
/// the ticket is read-only: no buttons, served dishes keep their mark.
class _KitchenTicket extends StatelessWidget {
  const _KitchenTicket({required this.outing});

  final Outing outing;

  // The receipt stays light in both themes, so its colours are fixed
  // (from the design's `.rc` receipt).
  static const _muted = Color(0xFF58636E);
  static const _perforation = Color(0xFFD3CEC4);

  @override
  Widget build(BuildContext context) {
    final venue = outing.venue!;
    final lines = outing.orderLines;
    final served = lines.length - outing.remainingToServe;
    final ordered = outing.ordersConfirmedCount;
    final people = outing.goingIds.length;
    final closed = outing.closedBill != null;
    final title = ['Kitchen', ?outing.tableLabel].join(' · ');
    final progress = closed
        ? 'Bill closed'
        : '$served of ${lines.length} served';
    final note = lines.isEmpty
        ? 'Nothing ordered yet.'
        : ordered < people
        ? '$ordered of $people ordered'
        : null;

    return Receipt(
      lines: const [],
      children: [
        Container(
          padding: const EdgeInsets.only(bottom: 6),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Receipt.ink, width: 2)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title.toUpperCase(),
                    semanticsLabel: title,
                    style: context
                        .amountStyle(18, color: Receipt.ink)
                        .copyWith(letterSpacing: 1.4),
                  ),
                ),
              ),
              if (lines.isNotEmpty)
                Text(
                  progress.toUpperCase(),
                  semanticsLabel: progress,
                  style: context.amountStyle(
                    15,
                    weight: FontWeight.w600,
                    color: _muted,
                  ),
                ),
            ],
          ),
        ),
        if (note != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              note,
              style: context.text.bodyMedium?.copyWith(color: _muted),
            ),
          ),
        for (final (i, line) in lines.indexed) ...[
          if (i > 0) const DashedLine(color: _perforation),
          _ServedLine(
            outingId: outing.id,
            line: line,
            dish: venue.menuItem(line.dishId).name,
            who: !line.shared
                ? outing.nameOf(line.ownerId)
                : line.sharers.isEmpty
                ? 'Shared · added by ${outing.nameOf(line.ownerId)}'
                : 'Shared by ${[for (final id in outing.sharersOf(line.ownerId, line.dishId)) outing.nameOf(id)].join(', ')}',
            served: outing.served.contains(line.key),
            locked: closed,
          ),
        ],
        if (lines.isNotEmpty) ...[
          const SizedBox(height: 4),
          const DashedLine(color: _perforation),
          const SizedBox(height: 6),
          MergeSemantics(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Food and drinks',
                    style: context.text.bodyMedium?.copyWith(color: _muted),
                  ),
                ),
                Text(
                  Money.sum([
                    for (final line in lines)
                      venue.menuItem(line.dishId).price * line.quantity,
                  ]).format(),
                  style: context.amountStyle(17, color: Receipt.ink),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// One order line: quantity, dish and who it is for, then **Mark served**,
/// or "Served" (tap to undo). When [locked] (the bill is closed) there is no
/// button: a served dish shows its mark, the others show nothing.
class _ServedLine extends StatelessWidget {
  const _ServedLine({
    required this.outingId,
    required this.line,
    required this.dish,
    required this.who,
    required this.served,
    this.locked = false,
  });

  final String outingId;
  final OrderLine line;
  final String dish;
  final String who;
  final bool served;
  final bool locked;

  static const _done = Color(0xFF2B7A4B);
  static const _button = Color(0xFF18232F);
  static const _amber = Color(0xFFF0B94A);

  @override
  Widget build(BuildContext context) {
    void toggle() =>
        context.read<OutingsProvider>().markServed(outingId, line.key, !served);
    final label = served ? 'Served' : 'Mark served';

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '${line.quantity}',
              style: context.amountStyle(17, color: Receipt.ink),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dish,
                    style: context.amountStyle(
                      15,
                      weight: FontWeight.w600,
                      color: Receipt.ink,
                    ),
                  ),
                  Text(
                    who,
                    style: context.text.bodySmall?.copyWith(
                      color: _KitchenTicket._muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (locked)
            served
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.check_circle_outline,
                        size: 16,
                        color: _done,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'SERVED',
                        semanticsLabel: 'Served',
                        style: context.amountStyle(13, color: _done),
                      ),
                    ],
                  )
                : const SizedBox.shrink()
          else
            Semantics(
              button: true,
              label: served ? '$dish served. Undo' : 'Mark $dish served',
              excludeSemantics: true,
              child: InkWell(
                onTap: toggle,
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  height: 48,
                  child: Center(
                    child: served
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.check_circle_outline,
                                  size: 16,
                                  color: _done,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  label.toUpperCase(),
                                  style: context.amountStyle(13, color: _done),
                                ),
                              ],
                            ),
                          )
                        : Container(
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _button,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              label.toUpperCase(),
                              style: context.amountStyle(13, color: _amber),
                            ),
                          ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A heading above a group: caps label on the start side, an optional
/// figure on the end side.
class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title, {this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: MergeSemantics(
        child: Row(
          children: [
            Expanded(child: VenueOverline(title)),
            if (trailing != null)
              Text(
                trailing,
                style: context.amountStyle(
                  14,
                  weight: FontWeight.w600,
                  color: context.colors.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A white group card with 1 dp lines between its rows.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) const Divider(),
              child,
            ],
          ],
        ),
      ),
    );
  }
}

/// A person row: avatar, name (and a line under it), then [trailing].
class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.member,
    required this.name,
    this.subtitle,
    this.amount,
    this.trailing,
  });

  final Member member;
  final String name;
  final String? subtitle;
  final String? amount;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    final amount = this.amount;
    final trailing = this.trailing;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            PersonAvatar(
              name: member.name,
              colorIndex: member.colorIndex,
              size: 30,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: context.text.bodyLarge),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: context.text.bodySmall?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (amount != null) ...[
              const SizedBox(width: 8),
              Text(
                amount,
                style: context.amountStyle(17, weight: FontWeight.w600),
              ),
            ],
            if (trailing != null) ...[const SizedBox(width: 8), trailing],
          ],
        ),
      ),
    );
  }
}

class _DepositsCard extends StatelessWidget {
  const _DepositsCard({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GroupTitle(
          // At a venue that takes full payment, everyone pays their whole
          // pre-order share before the booking (#28).
          outing.paysInFull ? 'Paid before' : 'Deposits',
          trailing:
              '${outing.depositsCollected.format()} of '
              '${outing.depositsTotal.format()}',
        ),
        _Group(
          children: [
            for (final m in outing.goingMembers)
              _PersonRow(
                member: m,
                name: outing.nameOf(m.id),
                trailing: outing.hasPaidDeposit(m.id)
                    ? const StatusChip(ChipStatus.paid)
                    : outing.hasPendingDeposit(m.id)
                    // Sent by InstaPay (#29): the venue confirms it.
                    ? FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        onPressed: () => _confirmDeposit(context, m.id),
                        child: Text(
                          'Confirm InstaPay',
                          semanticsLabel:
                              'Confirm the InstaPay deposit from '
                              '${outing.nameOf(m.id)}',
                        ),
                      )
                    : VenueTag(
                        'Due · ${outing.prepaymentOf(m.id).format()}',
                        tone: VenueTone.warn,
                        icon: Icons.schedule,
                      ),
              ),
          ],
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

/// The money: a scoreboard with what is still due (or the final score once
/// settled), the cash and InstaPay transfers to confirm, and everyone else.
class _PaymentsCard extends StatelessWidget {
  const _PaymentsCard({required this.outing});

  final Outing outing;

  /// How a settled share was paid, for the final score.
  static String _how(PaymentStatus status) => switch (status) {
    PaymentStatus.paidOnline => 'card',
    PaymentStatus.paidCash => 'cash',
    PaymentStatus.paidInstapay => 'InstaPay',
    _ => 'not paid',
  };

  @override
  Widget build(BuildContext context) {
    final outings = context.watch<OutingsProvider>();
    final md = context.matchDay;
    // The closed bill's shares once there is one, else the split so far.
    final shares = outing.shares;
    // What the members pay the venue: never negative (#38).
    final leftToPay = toCollect(shares);
    final giveBack = toGiveBack(shares);
    // Live, cash is confirmed only once the bill is closed.
    final canConfirmCash = outings.paymentsOpen(outing);
    final paidSoFar = Money.sum([
      for (final s in shares)
        if (outing.statusOf(s.personId).isSettled && s.toPay.isPositive)
          s.toPay,
    ]);
    final stillDue = leftToPay - paidSoFar;
    final settled = outing.status == OutingStatus.settled;
    // Normally settled with the last cash; this is the retry if that failed.
    final canSettle =
        outings.isLive &&
        outing.status == OutingStatus.billClosed &&
        outing.everyonePaid;
    final pending = [
      for (final s in shares)
        if (!s.isException && outing.statusOf(s.personId).isPending) s,
    ];
    final others = [
      for (final s in shares)
        if (!pending.contains(s)) s,
    ];
    final received = '${paidSoFar.format()} of ${leftToPay.format()} received';

    final ScoreboardPanel board;
    if (settled) {
      board = ScoreboardPanel(
        label: 'Final score',
        value: 'Settled',
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The design's green on the navy panel, in both themes.
                VenueTitle(
                  'Everyone has paid. Settled.',
                  size: 30,
                  color: MatchDayColors.dark.ok,
                ),
                const SizedBox(height: 8),
                FlipDigits(
                  leftToPay.formatNumber(),
                  unit: 'EGP IN',
                  semanticsLabel: '${leftToPay.format()} in',
                ),
              ],
            ),
          ),
          for (final s in shares)
            ScoreboardRow(
              leading: PersonAvatar(
                name: outing.member(s.personId).name,
                colorIndex: outing.member(s.personId).colorIndex,
                size: 30,
              ),
              name:
                  '${outing.nameOf(s.personId)} · '
                  '${s.isException
                      ? (outing.exceptionReasons[s.personId] ?? 'Exception').toLowerCase()
                      : s.owedBack.isPositive
                      ? 'gets back'
                      : _how(outing.statusOf(s.personId))}',
              trailing: Text(
                (s.owedBack.isPositive ? s.owedBack : s.toPay).formatNumber(),
                semanticsLabel: (s.owedBack.isPositive ? s.owedBack : s.toPay)
                    .format(),
                style: context.amountStyle(17, color: md.onScoreboard),
              ),
            ),
        ],
      );
    } else {
      board = ScoreboardPanel(
        label: received,
        value: 'Still due',
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FlipDigits(
                stillDue.formatNumber(),
                unit: 'EGP',
                semanticsLabel: '${stillDue.format()} still due',
              ),
            ),
          ),
          if (giveBack.isPositive)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Text(
                'You give back ${giveBack.format()}: deposits were more '
                'than some shares.',
                style: context.text.bodyMedium?.copyWith(color: md.amber),
              ),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _GroupTitle('Payments'),
        board,
        if (pending.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          MergeSemantics(
            child: Row(
              children: [
                const VenueOverline('To confirm'),
                const SizedBox(width: AppSpacing.sm),
                VenueTag('${pending.length}', tone: VenueTone.amber),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _Group(
            children: [
              for (final s in pending)
                _pendingRow(context, s, canConfirmCash: canConfirmCash),
            ],
          ),
        ],
        if (others.isNotEmpty && !settled) ...[
          const SizedBox(height: AppSpacing.md),
          _Group(
            children: [
              for (final s in others)
                _PersonRow(
                  member: outing.member(s.personId),
                  name: outing.nameOf(s.personId),
                  subtitle: s.isException
                      ? '${outing.exceptionReasons[s.personId] ?? 'Exception'}'
                            ' · pays 0'
                      : s.owedBack.isPositive
                      ? 'Give ${outing.nameOf(s.personId)} '
                            '${s.owedBack.format()} back'
                      : null,
                  amount: (s.owedBack.isPositive ? s.owedBack : s.toPay)
                      .formatNumber(),
                  trailing: s.isException
                      ? null
                      : s.owedBack.isPositive
                      ? const StatusChip(ChipStatus.owedBack)
                      : StatusChip(switch (outing.statusOf(s.personId)) {
                          PaymentStatus.paidOnline => ChipStatus.paidCard,
                          PaymentStatus.paidCash => ChipStatus.paidCash,
                          PaymentStatus.paidInstapay => ChipStatus.paidInstapay,
                          _ => ChipStatus.notPaid,
                        }),
                ),
            ],
          ),
        ],
        if (canSettle)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: FilledButton(
              onPressed: () => outings.settle(outing.id),
              child: const Text('Mark as settled'),
            ),
          ),
      ],
    );
  }

  /// A cash or InstaPay payment waiting for the venue: amount, status, and
  /// the button to confirm it once payments are open.
  Widget _pendingRow(
    BuildContext context,
    PersonShare share, {
    required bool canConfirmCash,
  }) {
    final id = share.personId;
    final name = outing.nameOf(id);
    final instapay = outing.statusOf(id) == PaymentStatus.instapayPending;
    final address = outing.likelyVenue.instapay;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PersonRow(
            member: outing.member(id),
            name: name,
            amount: share.toPay.format(),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: StatusChip(
              instapay ? ChipStatus.instapayPending : ChipStatus.cashPending,
            ),
          ),
          if (instapay && address != null) ...[
            const SizedBox(height: 8),
            Text(
              'Check $address for ${share.toPay.format()} from $name.',
              style: context.text.bodySmall?.copyWith(
                fontSize: 12,
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
          if (canConfirmCash) ...[
            const SizedBox(height: 8),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () =>
                  _confirmCash(context, id, share.toPay, instapay: instapay),
              child: Text(
                instapay ? 'Confirm InstaPay' : 'Confirm cash',
                semanticsLabel: instapay
                    ? 'Confirm InstaPay from $name'
                    : 'Confirm cash from $name',
              ),
            ),
          ],
        ],
      ),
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
