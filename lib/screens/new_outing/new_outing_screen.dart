import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../providers/user_provider.dart';
import '../../providers/venues_provider.dart';
import '../../router.dart';
import '../../theme/app_theme.dart';
import '../../widgets/add_friend_dialog.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/pick_time.dart';
import '../../widgets/venue_icon.dart';
import '../../widgets/venue_scene.dart';
import '../explore/explore_screen.dart';
import 'suggest_places_sheet.dart';

/// The line-up drawing for a kind of place.
SceneKind sceneKindOf(VenueKind kind) => switch (kind) {
  VenueKind.restaurant => SceneKind.restaurant,
  VenueKind.cafe => SceneKind.cafe,
  VenueKind.padel => SceneKind.padel,
  VenueKind.bowling => SceneKind.bowling,
  VenueKind.escapeRoom => SceneKind.escapeRoom,
};

/// One simple form: what, when, who is coming (drawn as the squad at the
/// first picked place) and where (one place, or a few to vote on).
class NewOutingScreen extends StatefulWidget {
  /// The route's arguments can be a venue id to start with already picked
  /// (from Explore's "Plan an outing here").
  const NewOutingScreen({super.key});

  @override
  State<NewOutingScreen> createState() => _NewOutingScreenState();
}

class _NewOutingScreenState extends State<NewOutingScreen> {
  final _name = TextEditingController();
  DateTime? _date;
  final _places = <Venue>[];
  final _friends = <Member>[];

  var _started = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
    // Friends who accept a request while this screen is open show up
    // without leaving it.
    _refreshFriends();
    _friendsTimer = Timer.periodic(
      const Duration(seconds: 8),
      (_) => _refreshFriends(),
    );
  }

  Timer? _friendsTimer;

  void _refreshFriends() {
    if (mounted) unawaited(context.read<UserProvider>().refreshFriends());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final start = ModalRoute.of(context)?.settings.arguments as String?;
    if (start != null) {
      _places.addAll(
        context.read<VenuesProvider>().venues.where((v) => v.id == start),
      );
    }
  }

  @override
  void dispose() {
    _friendsTimer?.cancel();
    _name.dispose();
    super.dispose();
  }

  /// What is still missing, or null when the form is ready.
  String? get _missing {
    if (_name.text.trim().isEmpty) return 'Give the outing a name';
    if (_places.isEmpty) return 'Pick at least one place';
    // No booking request outside a place's working hours.
    final date = _date;
    for (final place in _places) {
      if (date != null && !place.isOpen(date)) {
        return '${place.name} is closed then';
      }
    }
    if (_friends.isEmpty) return 'Invite at least one friend';
    return null;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (day == null || !mounted) return;
    final time = await pickTime(
      context,
      _date == null
          ? const TimeOfDay(hour: 20, minute: 0)
          : TimeOfDay.fromDateTime(_date!),
    );
    if (time == null) return;
    setState(() {
      _date = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    });
  }

  /// Changes only the time of the picked day (or picks both when no day is
  /// set yet).
  Future<void> _pickTime() async {
    final date = _date;
    if (date == null) return _pickDate();
    final time = await pickTime(context, TimeOfDay.fromDateTime(date));
    if (time == null || !mounted) return;
    setState(() {
      _date = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  /// Asks the AI for places (you + the invited friends) and ticks the ones
  /// the member chose. Null means they pick places themselves.
  Future<void> _suggestPlaces() async {
    final picked = await showSuggestPlacesSheet(
      context,
      groupSize: _friends.length + 1,
    );
    if (picked == null || !mounted) return;
    setState(() {
      for (final venue in picked) {
        if (!_places.any((p) => p.id == venue.id)) _places.add(venue);
      }
    });
  }

  void _create() {
    final id = context.read<OutingsProvider>().create(
      name: _name.text.trim(),
      date: _date,
      places: List.of(_places),
      friends: List.of(_friends),
    );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            _places.length > 1
                ? 'Outing created. Your friends can vote now.'
                : 'Outing created.',
          ),
        ),
      );
    Navigator.pushReplacementNamed(context, Routes.outing, arguments: id);
  }

  @override
  Widget build(BuildContext context) {
    final missing = _missing;
    final date = _date;
    final friends = context.watch<UserProvider>().friends;
    final venues = context.watch<VenuesProvider>();
    final muted = context.colors.onSurfaceVariant;
    final squad = [
      const SceneSeat(name: 'You', colorIndex: 0),
      for (final f in _friends)
        SceneSeat(name: f.name, colorIndex: f.colorIndex),
    ];
    final scenePlace = _places.firstOrNull;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.maybePop(context),
        ),
        titleSpacing: 4,
        title: Text(
          'NEW OUTING',
          semanticsLabel: 'New outing',
          style: context.amountStyle(30).copyWith(height: 1),
        ),
      ),
      body: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 24),
        children: [
          TextField(
            controller: _name,
            // The database rules allow names of 1-60 characters.
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'Name',
              hintText: 'e.g. Friday dinner',
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                flex: 6,
                child: _PickField(
                  label: 'Date',
                  icon: Icons.calendar_today_outlined,
                  value: date == null ? 'Pick a day' : Dates.short(date),
                  set: date != null,
                  onTap: _pickDate,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 5,
                child: _PickField(
                  label: 'Time',
                  icon: Icons.schedule,
                  value: date == null ? 'Pick a time' : Dates.time(date),
                  set: date != null,
                  onTap: _pickTime,
                ),
              ),
            ],
          ),
          if (date == null)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 6),
              child: Text(
                'Not sure yet? Leave it, and set it later.',
                style: context.text.bodyMedium?.copyWith(color: muted),
              ),
            )
          else
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => setState(() => _date = null),
                child: const Text('Decide later'),
              ),
            ),
          const SizedBox(height: 16),
          _Label('Your squad · ${squad.length}'),
          const SizedBox(height: 8),
          VenueScene(
            kind: sceneKindOf(scenePlace?.kind ?? VenueKind.cafe),
            caption: scenePlace?.name,
            seats: squad,
          ),
          const SizedBox(height: 8),
          Text(
            friends.isEmpty
                ? 'Add friends by their username to invite them.'
                : _friends.isEmpty
                ? 'Tap your friends to invite them.'
                : '${_friends.length + 1} people with you',
            style: context.text.bodyMedium?.copyWith(color: muted),
          ),
          const SizedBox(height: 8),
          if (friends.isEmpty)
            const AddFriendLink()
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final friend in friends)
                  FilterChip(
                    avatar: PersonAvatar(
                      name: friend.name,
                      colorIndex: friend.colorIndex,
                      size: 24,
                    ),
                    label: Text(friend.name),
                    selected: _friends.any((f) => f.id == friend.id),
                    onSelected: (on) => setState(() {
                      _friends.removeWhere((f) => f.id == friend.id);
                      if (on) _friends.add(friend);
                    }),
                  ),
              ],
            ),
          const SizedBox(height: 20),
          _Label(_places.length > 1 ? 'Where? · the squad votes' : 'Where?'),
          Text(
            _places.length > 1
                ? '${_places.length} places picked · your friends will vote'
                : 'Pick one place, or a few and let your friends vote.',
            style: context.text.bodyMedium?.copyWith(color: muted),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _suggestPlaces,
            icon: const Icon(Icons.lightbulb_outline, size: 20),
            label: const Text('Suggest places'),
          ),
          const SizedBox(height: 10),
          Material(
            clipBehavior: Clip.antiAlias,
            color: context.colors.surfaceContainerLowest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: context.colors.outlineVariant),
            ),
            child: Column(
              children: [
                for (final (i, venue) in venues.venues.indexed) ...[
                  if (i > 0) const Divider(indent: 16, endIndent: 16),
                  _PlaceTile(
                    venue: venue,
                    km: venues.distanceKm(venue),
                    closed: date != null && !venue.isOpen(date),
                    picked: _places.any((p) => p.id == venue.id),
                    onChanged: (on) => setState(() {
                      _places.removeWhere((p) => p.id == venue.id);
                      if (on) _places.add(venue);
                    }),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 16),
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: missing == null ? _create : null,
            child: Text(missing ?? 'Create and invite ${_friends.length}'),
          ),
        ),
      ),
    );
  }
}

/// A form section label ("Your squad · 4").
class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text,
        style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// A labelled field that opens a picker (date or time): icon + value.
class _PickField extends StatelessWidget {
  const _PickField({
    required this.label,
    required this.icon,
    required this.value,
    required this.set,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final String value;

  /// False while it still shows the "Pick a ..." placeholder.
  final bool set;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: colors.outline, width: 1.5),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Material(
          color: colors.surfaceContainerLowest,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: onTap,
            child: Semantics(
              button: true,
              label: label,
              child: Container(
                height: 52,
                padding: const EdgeInsetsDirectional.only(start: 14, end: 8),
                child: Row(
                  children: [
                    Icon(icon, size: 20, color: colors.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: set
                            ? context.amountStyle(18, weight: FontWeight.w600)
                            : context.text.bodyLarge?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One place to tick: a navy icon box, the name, and what it is, how far
/// and how booking works ("Closed then" first when it is closed at the
/// picked time).
class _PlaceTile extends StatelessWidget {
  const _PlaceTile({
    required this.venue,
    required this.picked,
    required this.closed,
    required this.onChanged,
    this.km,
  });

  final Venue venue;
  final bool picked;
  final bool closed;
  final double? km;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final km = this.km;
    final average = averageDish(venue);
    return CheckboxListTile(
      value: picked,
      onChanged: (on) => onChanged(on == true),
      contentPadding: const EdgeInsetsDirectional.only(start: 12, end: 8),
      secondary: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: md.scoreboard,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(venueIcon(venue.kind), size: 20, color: md.amber),
      ),
      title: Text(venue.name, style: context.text.bodyLarge),
      subtitle: Text(
        [
          if (closed) 'Closed then',
          venue.kind.label,
          venue.area,
          if (km != null) formatKm(km),
          if (average != null) '≈ ${average.format()}',
          if (venue.needsPreorder) 'order ahead',
          venue.policyLabel,
        ].join(' · '),
        style: context.text.bodySmall?.copyWith(
          color: closed ? md.err : context.colors.onSurfaceVariant,
          fontSize: 12,
        ),
      ),
    );
  }
}
