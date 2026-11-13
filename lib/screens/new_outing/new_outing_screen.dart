import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../providers/user_provider.dart';
import '../../providers/venues_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/add_friend_dialog.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/pick_time.dart';
import '../../widgets/venue_icon.dart';
import 'suggest_places_sheet.dart';

/// One simple form: what, when, where (one place or a few to vote on),
/// and who is coming.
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

    return Scaffold(
      appBar: AppBar(title: const Text('New outing')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          const _Section('What\'s the plan?'),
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
          const _Section('When?'),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.event_outlined),
                  label: Text(
                    date == null
                        ? 'Pick a day and time'
                        : '${Dates.short(date)} · ${Dates.time(date)}',
                  ),
                ),
              ),
              if (date != null) ...[
                const SizedBox(width: AppSpacing.sm),
                TextButton(
                  onPressed: () => setState(() => _date = null),
                  child: const Text('Decide later'),
                ),
              ],
            ],
          ),
          if (date == null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                'Not sure yet? Leave it, and set it later.',
                style: context.text.bodySmall,
              ),
            ),
          _Section(
            'Where?',
            subtitle: _places.length > 1
                ? '${_places.length} places picked · your friends will vote'
                : 'Pick one place, or a few and let your friends vote.',
          ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(AppSizes.minTouchTarget),
            ),
            onPressed: _suggestPlaces,
            icon: const Icon(Icons.auto_awesome_outlined),
            label: const Text('Suggest places'),
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final venue in context.watch<VenuesProvider>().venues)
                  CheckboxListTile(
                    value: _places.any((p) => p.id == venue.id),
                    onChanged: (on) => setState(() {
                      _places.removeWhere((p) => p.id == venue.id);
                      if (on == true) _places.add(venue);
                    }),
                    secondary: Icon(venueIcon(venue.kind)),
                    title: Text(venue.name),
                    subtitle: Text(
                      [
                        if (date != null && !venue.isOpen(date)) 'Closed then',
                        venue.kind.label,
                        venue.area,
                        if (venue.needsPreorder) 'order ahead',
                        if (venue.needsDeposit)
                          'deposit ${venue.deposit.format()}',
                      ].join(' · '),
                    ),
                  ),
              ],
            ),
          ),
          _Section(
            'Who\'s coming?',
            subtitle: friends.isEmpty
                ? 'Add friends by their username to invite them.'
                : _friends.isEmpty
                ? 'Tap your friends to invite them.'
                : '${_friends.length + 1} people with you',
          ),
          if (friends.isEmpty)
            const AddFriendLink()
          else
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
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
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: context.colors.surface,
          border: Border(top: BorderSide(color: context.colors.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
              ),
              onPressed: missing == null ? _create : null,
              child: Text(missing ?? 'Create outing'),
            ),
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, {this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl, bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: context.text.titleMedium),
          if (subtitle != null) Text(subtitle!, style: context.text.bodySmall),
        ],
      ),
    );
  }
}
