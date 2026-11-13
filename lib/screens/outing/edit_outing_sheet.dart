import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../providers/user_provider.dart';
import '../../providers/venues_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/add_friend_dialog.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/pick_time.dart';

/// Organizer only: change the date, invite more friends, or cancel the
/// outing.
Future<void> showEditOutingSheet(BuildContext context, Outing outing) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _EditOutingSheet(outing: outing),
  );
}

class _EditOutingSheet extends StatefulWidget {
  const _EditOutingSheet({required this.outing});

  final Outing outing;

  @override
  State<_EditOutingSheet> createState() => _EditOutingSheetState();
}

class _EditOutingSheetState extends State<_EditOutingSheet> {
  late DateTime? _date = widget.outing.date;
  final _newFriends = <Member>[];

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final start = _date ?? now;
    final day = await showDatePicker(
      context: context,
      initialDate: start.isBefore(now) ? now : start,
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

  /// Asks first, then cancels the outing for everyone. The outing page
  /// stays open and shows that it is cancelled.
  Future<void> _cancelOuting() async {
    final outing = widget.outing;
    final actions = context.read<OutingsProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showConfirmSheet(
      context,
      title: 'Cancel ${outing.name}?',
      lines: const [],
      note:
          'Everyone in it will see that it is cancelled. '
          "This can't be undone.",
      confirmLabel: 'Cancel outing',
      cancelLabel: 'Keep it',
    );
    if (!ok || !mounted) return;
    actions.cancel(outing.id);
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('${outing.name} is cancelled.')));
  }

  @override
  Widget build(BuildContext context) {
    final outing = widget.outing;
    final date = _date;
    final friends = context.watch<UserProvider>().friends;
    final notInvited = [
      for (final f in friends)
        if (!outing.members.any((m) => m.id == f.id)) f,
    ];
    // Like New outing: a new time must be when every place is open.
    final venues = context.watch<VenuesProvider>();
    final places = [
      for (final p
          in outing.venue != null ? [outing.venue!] : outing.candidates)
        venues.tryById(p.id) ?? p,
    ];
    final closed = date == null || date == outing.date
        ? null
        : places.where((p) => !p.isOpen(date)).firstOrNull;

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
              Text('Edit ${outing.name}', style: context.text.titleLarge),
              const SizedBox(height: AppSpacing.lg),
              Text('When?', style: context.text.titleMedium),
              const SizedBox(height: AppSpacing.sm),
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
              const SizedBox(height: AppSpacing.xl),
              Text('Invite more friends', style: context.text.titleMedium),
              const SizedBox(height: AppSpacing.sm),
              if (notInvited.isEmpty) ...[
                Text(
                  friends.isEmpty
                      ? 'Add friends by their username to invite them.'
                      : 'All your friends are already invited.',
                  style: context.text.bodySmall,
                ),
                const AddFriendLink(),
              ] else
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final f in notInvited)
                      FilterChip(
                        avatar: PersonAvatar(
                          name: f.name,
                          colorIndex: f.colorIndex,
                          size: 24,
                        ),
                        label: Text(f.name),
                        selected: _newFriends.any((n) => n.id == f.id),
                        onSelected: (on) => setState(() {
                          _newFriends.removeWhere((n) => n.id == f.id);
                          if (on) _newFriends.add(f);
                        }),
                      ),
                  ],
                ),
              const SizedBox(height: AppSpacing.xl),
              if (closed != null) ...[
                Text(
                  '${closed.name} is closed then. Pick another time.',
                  style: context.text.bodyMedium?.copyWith(
                    color: context.colors.error,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
                ),
                onPressed: closed != null
                    ? null
                    : () {
                        final actions = context.read<OutingsProvider>();
                        if (date != outing.date) {
                          actions.setDate(outing.id, date);
                        }
                        if (_newFriends.isNotEmpty) {
                          actions.invite(outing.id, _newFriends);
                        }
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            const SnackBar(content: Text('Outing updated.')),
                          );
                      },
                child: const Text('Save changes'),
              ),
              if (outing.status.canCancel) ...[
                const SizedBox(height: AppSpacing.sm),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: context.colors.error,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: _cancelOuting,
                  icon: const Icon(Icons.event_busy),
                  label: const Text('Cancel outing'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
