import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models.dart';
import '../../data/outings_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/person_avatar.dart';

/// The reasons someone can pay 0. English for now.
const exceptionReasonChoices = ['Birthday', 'Treat', 'Guest'];

/// Who pays 0 on this bill. The organizer can change it; everyone else
/// sees it read-only.
Future<void> showExceptionsSheet(BuildContext context, Outing outing) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _ExceptionsSheet(outing: outing),
  );
}

class _ExceptionsSheet extends ConsumerStatefulWidget {
  const _ExceptionsSheet({required this.outing});

  final Outing outing;

  @override
  ConsumerState<_ExceptionsSheet> createState() => _ExceptionsSheetState();
}

class _ExceptionsSheetState extends ConsumerState<_ExceptionsSheet> {
  late final Map<String, String> _reasons = {...widget.outing.exceptionReasons};

  @override
  Widget build(BuildContext context) {
    final outing = widget.outing;
    final canEdit = outing.isOrganizer;
    final everyoneFree = _reasons.length >= outing.members.length;
    final organizer = outing.member(outing.organizerId).name;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            0,
            AppSpacing.screen,
            AppSpacing.lg,
          ),
          children: [
            Text('Who pays 0?', style: context.text.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              canEdit
                  ? 'Their part is split equally between everyone else.'
                  : 'Only $organizer, the organizer, can change this. Their '
                        'part is split equally between everyone else.',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            for (final m in outing.members) _row(context, outing, m, canEdit),
            if (canEdit) ...[
              if (everyoneFree)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(
                    'At least one person has to pay.',
                    style: context.text.bodyMedium?.copyWith(
                      color: context.colors.error,
                    ),
                  ),
                ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
                ),
                onPressed: everyoneFree
                    ? null
                    : () {
                        ref
                            .read(outingsProvider.notifier)
                            .setExceptions(outing.id, _reasons);
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            const SnackBar(
                              content: Text('The bill is split again.'),
                            ),
                          );
                      },
                child: const Text('Save and split again'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, Outing outing, Member m, bool canEdit) {
    final reason = _reasons[m.id];
    final paid = outing.statusOf(m.id).isSettled;
    final name = outing.displayName(m.id);

    final avatar = PersonAvatar(name: m.name, colorIndex: m.colorIndex);
    final status = reason == null ? 'Pays their part' : 'Pays 0 · $reason';

    // Rows nobody can change are plain text (a disabled switch would make
    // the text too faint to read).
    if (!canEdit || paid) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: avatar,
        title: Text(name),
        subtitle: Text(paid ? 'Already paid · $status' : status),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: avatar,
          title: Text(name),
          subtitle: Text(status),
          value: reason != null,
          onChanged: (on) => setState(() {
            if (on) {
              _reasons[m.id] = exceptionReasonChoices.first;
            } else {
              _reasons.remove(m.id);
            }
          }),
        ),
        if (canEdit && reason != null)
          Padding(
            padding: const EdgeInsets.only(left: 52, bottom: AppSpacing.sm),
            child: Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final choice in exceptionReasonChoices)
                  ChoiceChip(
                    label: Text(choice),
                    selected: reason == choice,
                    onSelected: (_) => setState(() => _reasons[m.id] = choice),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
