import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/dates.dart';
import '../../data/fake_data.dart';
import '../../data/models.dart';
import '../../data/outings_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/person_avatar.dart';

/// Organizer only: change the date and invite more friends.
Future<void> showEditOutingSheet(BuildContext context, Outing outing) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _EditOutingSheet(outing: outing),
  );
}

class _EditOutingSheet extends ConsumerStatefulWidget {
  const _EditOutingSheet({required this.outing});

  final Outing outing;

  @override
  ConsumerState<_EditOutingSheet> createState() => _EditOutingSheetState();
}

class _EditOutingSheetState extends ConsumerState<_EditOutingSheet> {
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
    final time = await showTimePicker(
      context: context,
      initialTime: _date == null
          ? const TimeOfDay(hour: 20, minute: 0)
          : TimeOfDay.fromDateTime(_date!),
    );
    if (time == null) return;
    setState(() {
      _date = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    });
  }

  @override
  Widget build(BuildContext context) {
    final outing = widget.outing;
    final date = _date;
    final notInvited = [
      for (final f in FakeData.friends)
        if (!outing.members.any((m) => m.id == f.id)) f,
    ];

    return SafeArea(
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
            if (notInvited.isEmpty)
              Text(
                'All your friends are already invited.',
                style: context.text.bodySmall,
              )
            else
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
                      selected: _newFriends.contains(f),
                      onSelected: (on) => setState(() {
                        on ? _newFriends.add(f) : _newFriends.remove(f);
                      }),
                    ),
                ],
              ),
            const SizedBox(height: AppSpacing.xl),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
              ),
              onPressed: () {
                final actions = ref.read(outingsProvider.notifier);
                if (date != outing.date) actions.setDate(outing.id, date);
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
          ],
        ),
      ),
    );
  }
}
