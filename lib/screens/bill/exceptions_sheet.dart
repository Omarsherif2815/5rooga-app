import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../services/backend_api.dart';
import '../../services/services.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/person_avatar.dart';

/// The reasons someone can pay 0. English for now.
const exceptionReasonChoices = ['Birthday', 'Treat', 'Guest'];

/// Shown when the AI couldn't answer (timeout, no connection, server error).
const aiFallbackText = "Couldn't read that. Pick people below instead.";

/// Shown when the backend (or its Gemini key) isn't set up yet.
const aiNotSetUpText = "AI suggestions aren't set up yet. Pick people below.";

/// Who pays 0 on this bill. Lists the people going (only they are on the
/// bill). The organizer can change it until the bill is closed; everyone
/// else (and the organizer after that) sees it read-only.
///
/// The organizer can also describe it in a sentence ("It's Omar's
/// birthday"): the AI on our backend suggests who pays 0, the sheet shows
/// a preview, and Apply saves it. The manual list is always there too.
Future<void> showExceptionsSheet(BuildContext context, Outing outing) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _ExceptionsSheet(outing: outing),
  );
}

class _ExceptionsSheet extends StatefulWidget {
  const _ExceptionsSheet({required this.outing});

  final Outing outing;

  @override
  State<_ExceptionsSheet> createState() => _ExceptionsSheetState();
}

class _ExceptionsSheetState extends State<_ExceptionsSheet> {
  late final Map<String, String> _reasons = {
    for (final e in widget.outing.exceptionReasons.entries)
      if (widget.outing.goingIds.contains(e.key)) e.key: e.value,
  };

  final _text = TextEditingController();
  var _asking = false;
  SplitRules? _suggestion;
  String? _aiMessage;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Sends the organizer's sentence to the AI and shows its suggestion.
  Future<void> _ask(BackendApi api) async {
    final text = _text.text.trim();
    if (text.isEmpty) {
      setState(() => _aiMessage = 'Write a sentence first.');
      return;
    }
    setState(() {
      _asking = true;
      _aiMessage = null;
      _suggestion = null;
    });
    SplitRules? suggestion;
    String? message;
    try {
      suggestion = await api.splitRules(outingId: widget.outing.id, text: text);
    } on BackendException catch (e) {
      final notSetUp = e.code == 'AI_NOT_SET_UP' || e.code == 'NOT_SET_UP';
      message = notSetUp ? aiNotSetUpText : aiFallbackText;
    } catch (_) {
      // Timeout or no connection.
      message = aiFallbackText;
    }
    if (!mounted) return;
    setState(() {
      _asking = false;
      _suggestion = suggestion;
      _aiMessage = message;
    });
  }

  /// Saves who pays 0 (with the AI's [note], if it came from the AI),
  /// closes the sheet and says so when the bill changed.
  void _save(Map<String, String> reasons, {String? note}) {
    final changed = context.read<OutingsProvider>().setExceptions(
      widget.outing.id,
      reasons,
      note: note,
    );
    Navigator.pop(context);
    if (!changed) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('The bill is split again.')));
  }

  @override
  Widget build(BuildContext context) {
    final outing = widget.outing;
    final canEdit = outing.canEditExceptions;
    final going = outing.goingMembers;
    // The same check as OutingsProvider.setExceptions.
    final everyoneFree = going.every((m) => _reasons.containsKey(m.id));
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
                  : outing.isOrganizer
                  ? "The bill is closed, so this can't change any more."
                  : 'Only $organizer, the organizer, can change this. Their '
                        'part is split equally between everyone else.',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            if (canEdit) ...[
              _describeIt(context, outing),
              const Divider(height: AppSpacing.xl),
              Text('Or pick people', style: context.text.titleSmall),
            ],
            for (final m in going) _row(context, outing, m, canEdit),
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
                onPressed: everyoneFree ? null : () => _save(_reasons),
                child: const Text('Save and split again'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// "Describe it": a sentence for the AI, then its preview and Apply.
  Widget _describeIt(BuildContext context, Outing outing) {
    final api = context.read<Services>().backend;
    final suggestion = _suggestion;
    // Only people going can pay 0 (the backend checks this too).
    final found = {
      for (final e
          in suggestion?.exceptions.entries ??
              const <MapEntry<String, String>>[])
        if (outing.goingIds.contains(e.key)) e.key: e.value,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Describe it', style: context.text.titleSmall),
        const SizedBox(height: AppSpacing.sm),
        if (api == null)
          Text(aiNotSetUpText, style: context.text.bodySmall)
        else ...[
          TextField(
            controller: _text,
            maxLength: 300,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Who pays 0, and why?',
              hintText: "e.g. It's Omar's birthday, he doesn't pay",
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, AppSizes.minTouchTarget),
              ),
              onPressed: _asking ? null : () => _ask(api),
              child: Text(_asking ? 'Reading…' : 'Suggest'),
            ),
          ),
        ],
        if (_aiMessage case final message?)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              message,
              style: context.text.bodyMedium?.copyWith(
                color: context.colors.error,
              ),
            ),
          ),
        if (suggestion != null)
          Container(
            margin: const EdgeInsets.only(top: AppSpacing.md),
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: context.colors.surfaceContainer,
              borderRadius: BorderRadius.circular(AppRadius.control),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  found.isEmpty
                      ? 'Nobody to mark as paying 0 in that. Pick people '
                            'below.'
                      : suggestion.note ?? 'Suggested:',
                  style: context.text.bodyMedium,
                ),
                if (found.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (final e in found.entries)
                        Chip(
                          label: Text(
                            '${outing.displayName(e.key)} · ${e.value}',
                          ),
                        ),
                    ],
                  ),
                ],
                for (final text in suggestion.ignored)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: Text(
                      'Not applied: $text',
                      style: context.text.bodySmall,
                    ),
                  ),
                if (found.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
                    ),
                    onPressed: () => _save(found, note: suggestion.note),
                    child: const Text('Apply'),
                  ),
                ],
              ],
            ),
          ),
      ],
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
