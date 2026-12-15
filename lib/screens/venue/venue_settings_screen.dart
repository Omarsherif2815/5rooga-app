import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../logic/hours.dart';
import '../../logic/money.dart';
import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/user_provider.dart';
import '../../providers/venues_provider.dart';
import '../../router.dart';
import '../../services/cloudinary_api.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/change_password_sheet.dart';
import '../../widgets/edit_profile_sheet.dart';
import '../../widgets/notifications_bell.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/scoreboard_panel.dart';
import '../../widgets/pick_time.dart';
import '../../widgets/profile_photo_button.dart';
import '../../widgets/venue_icon.dart';
import 'my_venue.dart';

/// The venue's rules for guests: ordering ahead, the deposit and the
/// working hours.
///
/// Signed in for real, it also shows the manager's account, with their
/// profile photo (the same control as a member's Profile).
class VenueSettingsScreen extends StatelessWidget {
  const VenueSettingsScreen({super.key, this.pickPhoto = pickWithImagePicker});

  /// How a profile photo is picked; tests pass a fake.
  final PhotoPicker pickPhoto;

  /// Saturday first, as the week runs in Egypt (indexes into
  /// [weekdayKeys] and [Dates.weekdays]).
  static const _week = [5, 6, 0, 1, 2, 3, 4];

  /// Opens the hours of day [i] ([weekdayKeys]) and saves the answer.
  static Future<void> _editDay(
    BuildContext context,
    String venueId,
    Venue venue,
    int i,
  ) async {
    final day = weekdayKeys[i];
    final actions = context.read<VenuesProvider>();
    final result = await showDialog<({DayHours? hours})>(
      context: context,
      builder: (context) => _DayHoursDialog(
        day: Dates.weekdays[i],
        initial: venue.hours == null
            ? const DayHours('12:00', '00:00')
            : venue.hours![day],
      ),
    );
    if (result == null || !context.mounted) return;
    // No hours yet means always open: the first edit starts every day at
    // the default, so the other six days don't close by accident.
    final hours = {
      ...(venue.hours ??
          {for (final d in weekdayKeys) d: const DayHours('12:00', '00:00')}),
    };
    final picked = result.hours;
    if (picked == null) {
      hours.remove(day);
    } else {
      hours[day] = picked;
    }
    // No hours at all would mean "always open".
    if (hours.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Keep at least one day open.')),
      );
      return;
    }
    actions.setHours(venueId, hours);
  }

  @override
  Widget build(BuildContext context) {
    final live = !(context.read<AuthProvider?>()?.isDemo ?? true);
    final venueId = myVenueId(context);
    final venues = context.watch<VenuesProvider>();
    final venue = venues.tryById(venueId);
    final actions = context.read<VenuesProvider>();
    if (venue == null) return const VenueNotLoaded(title: 'Venue');
    // Only the database's copy can be changed (see VenueReadOnlyNote).
    final canEdit = venues.canEdit;
    final md = context.matchDay;
    final muted = context.text.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, AppSpacing.xl),
          children: [
            const Row(
              children: [
                Expanded(child: VenueTitle('Venue')),
                NotificationsBell(),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            // The manager's own account comes first (change #25).
            if (live) ...[
              Row(
                children: [
                  const Expanded(child: VenueOverline('Your account')),
                  Text(
                    'SET UP BY ADMIN',
                    semanticsLabel: 'Set up by admin',
                    style: context.overline(color: md.amberText),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              _AccountCard(pickPhoto: pickPhoto),
              const SizedBox(height: AppSpacing.lg),
            ],
            const VenueReadOnlyNote(),
            ScoreboardPanel(
              label: 'Working hours',
              value: canEdit ? 'Tap a day to edit' : null,
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (n, i) in _week.indexed)
                        Expanded(
                          child: _DayCell(
                            first: n == 0,
                            day: Dates.weekdays[i],
                            hours: venue.hours?[weekdayKeys[i]],
                            notSet: venue.hours == null,
                            onTap: canEdit
                                ? () => _editDay(context, venueId, venue, i)
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Booking requests outside these hours are turned down '
              'automatically.',
              style: muted,
            ),
            const SizedBox(height: AppSpacing.lg),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: md.scoreboard,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(venueIcon(venue.kind), color: md.amber),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(venue.name, style: context.text.titleLarge),
                          Text(
                            '${venue.kind.label} · ${venue.area}',
                            style: muted,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (venues.canLocate || venues.canAddCoverPhoto) ...[
              const SizedBox(height: AppSpacing.lg),
              const VenueOverline('Your page'),
              const SizedBox(height: AppSpacing.sm),
              _PlaceCard(venueId: venueId, pickPhoto: pickPhoto),
            ],
            const SizedBox(height: AppSpacing.lg),
            const VenueOverline('Rules for guests'),
            const SizedBox(height: AppSpacing.sm),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile(
                    title: const Text('Guests order ahead'),
                    subtitle: const Text(
                      'Everyone orders from your menu in the app before they '
                      'come.',
                    ),
                    value: venue.needsPreorder,
                    onChanged: canEdit
                        ? (v) => actions.setNeedsPreorder(venueId, v)
                        : null,
                  ),
                  const Divider(),
                  // What guests pay before the booking (#28).
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Payment before the booking',
                          style: context.text.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        SegmentedButton<PaymentPolicy>(
                          showSelectedIcon: false,
                          style: SegmentedButton.styleFrom(
                            backgroundColor: md.fill,
                            foregroundColor: context.colors.onSurface,
                            selectedBackgroundColor: md.scoreboard,
                            selectedForegroundColor: md.amber,
                            side: BorderSide.none,
                            minimumSize: const Size(48, 48),
                            textStyle: context.amountStyle(
                              14,
                              weight: FontWeight.w600,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          segments: const [
                            ButtonSegment(
                              value: PaymentPolicy.none,
                              label: Text('At venue'),
                              tooltip: 'Pay at the venue',
                            ),
                            ButtonSegment(
                              value: PaymentPolicy.deposit,
                              label: Text('Deposit'),
                            ),
                            ButtonSegment(
                              value: PaymentPolicy.full,
                              label: Text('Full'),
                              tooltip: 'Full payment',
                            ),
                          ],
                          selected: {venue.paymentPolicy},
                          onSelectionChanged: canEdit
                              ? (s) =>
                                    actions.setPaymentPolicy(venueId, s.first)
                              : null,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(_policyHelp(venue), style: muted),
                      ],
                    ),
                  ),
                  if (venue.paymentPolicy == PaymentPolicy.deposit) ...[
                    const Divider(),
                    ListTile(
                      title: const Text('Deposit per person'),
                      subtitle: Text(
                        venue.needsDeposit
                            ? '${venue.deposit.format()}. It comes off their '
                                  'share of the bill.'
                            : 'Not set yet, so guests pay nothing before.',
                      ),
                      trailing: const Icon(Icons.edit_outlined),
                      enabled: canEdit,
                      onTap: () async {
                        final value = await showDialog<Money>(
                          context: context,
                          builder: (context) =>
                              _DepositDialog(initial: venue.deposit),
                        );
                        if (value != null) {
                          actions.setDeposit(venueId, value);
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text('Changes apply to outings planned from now on.', style: muted),
            const SizedBox(height: AppSpacing.lg),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.error,
                  minimumSize: const Size(48, 48),
                ),
                onPressed: () => signOutAndLeave(context),
                icon: const Icon(Icons.logout),
                label: const Text('Sign out'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One day of the hours grid on the scoreboard: "SAT", opening and closing
/// time (short, 12-hour), "Closed" or "Not set". Tap to edit.
class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.first,
    required this.day,
    required this.hours,
    required this.notSet,
    required this.onTap,
  });

  final bool first;

  /// "Saturday".
  final String day;

  /// Null when closed (or [notSet]).
  final DayHours? hours;
  final bool notSet;
  final VoidCallback? onTap;

  /// "9:00 AM" becomes "9 AM"; "9:30 AM" stays.
  static String _short(String hhmm) => timeLabel(hhmm).replaceAll(':00 ', ' ');

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final hours = this.hours;
    final spoken = notSet ? 'Not set' : hours?.label ?? 'Closed';
    final lines = notSet
        ? ['Not set']
        : hours == null
        ? ['Closed']
        : [_short(hours.open), _short(hours.close)];
    final style = context
        .amountStyle(12, weight: FontWeight.w600, color: md.onScoreboard)
        .copyWith(height: 1.15);

    return Semantics(
      button: onTap != null,
      label: '$day, $spoken',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          decoration: BoxDecoration(
            border: first
                ? null
                : BorderDirectional(
                    start: BorderSide(
                      color: md.onScoreboard.withValues(alpha: .1),
                    ),
                  ),
          ),
          child: Column(
            children: [
              Text(
                day.substring(0, 3).toUpperCase(),
                style: context
                    .amountStyle(13, color: md.amber)
                    .copyWith(letterSpacing: 1),
              ),
              const SizedBox(height: 2),
              for (final line in lines)
                Text(
                  line,
                  textAlign: TextAlign.center,
                  style: hours == null
                      ? style.copyWith(color: md.scoreboardMuted)
                      : style,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Where the venue is (so guests see how far away it is) and its cover
/// photo (shown at the top of its page on Explore).
class _PlaceCard extends StatelessWidget {
  const _PlaceCard({required this.venueId, required this.pickPhoto});

  final String venueId;
  final PhotoPicker pickPhoto;

  static void _say(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickOnMap(BuildContext context) async {
    final ok = await Navigator.pushNamed(
      context,
      Routes.manageMap,
      arguments: venueId,
    );
    if (ok != true || !context.mounted) return;
    final venue = context.read<VenuesProvider>().tryById(venueId);
    if (venue == null) return;
    _say(
      context,
      'Location saved at ${_place(venue)}. Guests now see how far away you are.',
    );
  }

  Future<void> _setLocation(BuildContext context) async {
    final venues = context.read<VenuesProvider>();
    final ok = await venues.setLocationHere(venueId);
    if (!context.mounted) return;
    final venue = venues.tryById(venueId);
    _say(
      context,
      ok && venue != null
          ? 'Location saved at ${_place(venue)}. Guests now see how far '
                'away you are.'
          : 'Turn on location to set where your venue is.',
    );
  }

  Future<void> _changeCover(BuildContext context) async {
    final venues = context.read<VenuesProvider>();
    final path = await choosePhoto(context, pickPhoto);
    if (path == null || !context.mounted) return;
    try {
      await venues.setCoverPhoto(venueId, path);
      if (context.mounted) _say(context, 'Cover photo updated.');
    } on http.ClientException {
      if (context.mounted) _say(context, 'No internet connection.');
    } on Exception {
      if (context.mounted) {
        _say(context, "Couldn't upload the photo. Try again.");
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final venues = context.watch<VenuesProvider>();
    final venue = venues.tryById(venueId);
    if (venue == null) return const SizedBox.shrink();
    final canEdit = venues.canEdit;
    final hasLocation = venue.lat != null && venue.lng != null;
    final photo = venue.photoUrl;
    final cover = photo != null && photo.startsWith('https://') ? photo : null;
    final buttonStyle = TextButton.styleFrom(
      minimumSize: const Size(AppSizes.minTouchTarget, AppSizes.minTouchTarget),
    );
    const spinner = SizedBox.square(
      dimension: 24,
      child: CircularProgressIndicator(strokeWidth: 2),
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (venues.canLocate)
            ListTile(
              leading: const Icon(Icons.place_outlined),
              title: const Text('Location'),
              subtitle: Text(
                hasLocation
                    ? 'Set at ${_place(venue)}. Guests see how far away you are.'
                    : 'Not set. Tap while you are at the venue.',
              ),
              trailing: venues.locating
                  ? Semantics(label: 'Finding your location', child: spinner)
                  : TextButton(
                      style: buttonStyle,
                      onPressed: canEdit ? () => _setLocation(context) : null,
                      child: Text(hasLocation ? 'Update' : 'Use my location'),
                    ),
            ),
          ListTile(
            leading: const Icon(Icons.map_outlined),
            title: const Text('Choose on map'),
            subtitle: const Text('Tap where your venue is instead.'),
            trailing: TextButton(
              style: buttonStyle,
              onPressed: canEdit ? () => _pickOnMap(context) : null,
              child: const Text('Open map'),
            ),
          ),
          if (venues.canAddCoverPhoto) const Divider(),
          if (venues.canAddCoverPhoto)
            ListTile(
              leading: cover != null
                  ? ExcludeSemantics(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.small),
                        child: Image.network(
                          CloudinaryApi.thumb(cover, 120),
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stack) =>
                              const Icon(Icons.image_outlined),
                        ),
                      ),
                    )
                  : const Icon(Icons.image_outlined),
              title: const Text('Cover photo'),
              subtitle: Text(
                cover != null
                    ? 'Shown at the top of your page.'
                    : 'No cover photo yet.',
              ),
              trailing: venues.uploadingCover
                  ? Semantics(label: 'Uploading photo', child: spinner)
                  : TextButton(
                      style: buttonStyle,
                      onPressed: canEdit ? () => _changeCover(context) : null,
                      child: Text(cover != null ? 'Change photo' : 'Add photo'),
                    ),
            ),
        ],
      ),
    );
  }
}

/// The manager's name, email, profile photo and password.
class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.pickPhoto});

  final PhotoPicker pickPhoto;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>().user;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            PersonAvatar(
              name: user.name.isEmpty ? user.email : user.name,
              colorIndex: 0,
              size: 56,
              photoUrl: user.photoUrl,
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (user.name.isNotEmpty)
                    Text(user.name, style: context.text.titleMedium),
                  Text(user.email, style: context.text.bodySmall),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const EditProfileButton(),
                      ProfilePhotoButton(pickPhoto: pickPhoto),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                          ),
                        ),
                        onPressed: () => showChangePasswordSheet(context),
                        icon: const Icon(Icons.lock_outline),
                        label: const Text('Change password'),
                      ),
                    ],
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

/// What the chosen payment policy means for guests.
String _policyHelp(Venue venue) => switch (venue.paymentPolicy) {
  PaymentPolicy.none =>
    'Pay at the venue: once you accept, the outing is booked. Everyone '
        'pays at the end.',
  PaymentPolicy.deposit =>
    'Deposit: a fixed amount per person after you accept. It comes off '
        'their share of the bill.',
  PaymentPolicy.full =>
    'Full payment: after you accept, each person pays their whole share of '
        'the pre-order. Only extras are left at the end.'
        '${venue.needsPreorder ? '' : ' Turn on "Guests order ahead" so there is a pre-order to pay.'}',
};

class _DepositDialog extends StatefulWidget {
  const _DepositDialog({required this.initial});

  final Money initial;

  @override
  State<_DepositDialog> createState() => _DepositDialogState();
}

class _DepositDialogState extends State<_DepositDialog> {
  late final _amount = TextEditingController(
    text: '${widget.initial.piastres ~/ 100}',
  );

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pounds = int.tryParse(_amount.text);
    return AlertDialog(
      title: const Text('Deposit per person'),
      content: TextField(
        controller: _amount,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: 'Amount',
          suffixText: 'EGP',
          helperText: '0 means no deposit',
          errorText: pounds == null ? 'Enter an amount' : null,
        ),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: pounds == null
              ? null
              : () => Navigator.pop(context, Money.egp(pounds)),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// The venue's InstaPay address (optional). Pops the text; empty removes it.
class _InstapayDialog extends StatefulWidget {
  const _InstapayDialog({required this.initial});

  final String initial;

  @override
  State<_InstapayDialog> createState() => _InstapayDialogState();
}

class _InstapayDialogState extends State<_InstapayDialog> {
  late final _address = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('InstaPay address'),
      content: TextField(
        controller: _address,
        autofocus: true,
        maxLength: 60,
        decoration: const InputDecoration(
          labelText: 'Address or phone number',
          hintText: 'cafenile@instapay',
          helperText: 'Leave empty to remove it',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _address.text.trim()),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// One day's hours: open or closed, and the opening and closing time
/// (12-hour, AM / PM). Pops `(hours: null)` for closed.
class _DayHoursDialog extends StatefulWidget {
  const _DayHoursDialog({required this.day, required this.initial});

  final String day;

  /// Null when the day is closed.
  final DayHours? initial;

  @override
  State<_DayHoursDialog> createState() => _DayHoursDialogState();
}

class _DayHoursDialogState extends State<_DayHoursDialog> {
  late bool _open = widget.initial != null;
  late String _opens = widget.initial?.open ?? '12:00';
  late String _closes = widget.initial?.close ?? '00:00';

  static TimeOfDay _toTime(String hhmm) =>
      TimeOfDay(hour: minutesOf(hhmm) ~/ 60, minute: minutesOf(hhmm) % 60);

  static String _toHhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pick(bool opening) async {
    final time = await pickTime(context, _toTime(opening ? _opens : _closes));
    if (time == null) return;
    setState(() {
      if (opening) {
        _opens = _toHhmm(time);
      } else {
        _closes = _toHhmm(time);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.day),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(_open ? 'Open' : 'Closed'),
            value: _open,
            onChanged: (v) => setState(() => _open = v),
          ),
          if (_open) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Opens'),
              trailing: Text(timeLabel(_opens)),
              onTap: () => _pick(true),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Closes'),
              subtitle: DayHours(_opens, _closes).overnight
                  ? const Text('The next morning')
                  : null,
              trailing: Text(timeLabel(_closes)),
              onTap: () => _pick(false),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, (
            hours: _open ? DayHours(_opens, _closes) : null,
          )),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// The venue's position as "30.0609, 31.2234", so the manager can see
/// which place was saved.
String _place(Venue venue) =>
    '${venue.lat?.toStringAsFixed(4)}, ${venue.lng?.toStringAsFixed(4)}';
