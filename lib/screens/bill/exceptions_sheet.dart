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
    backgroundColor: context.colors.surfaceContainerLowest,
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
    } catch (e) {
      message = aiErrorText(e);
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

  /// "Save · 1 person pays 0".
  static String _saveLabel(int count) => switch (count) {
    0 => 'Save · nobody pays 0',
    1 => 'Save · 1 person pays 0',
    _ => 'Save · $count people pay 0',
  };

  @override
  Widget build(BuildContext context) {
    final outing = widget.outing;
    final md = context.matchDay;
    final canEdit = outing.canEditExceptions;
    final going = outing.goingMembers;
    // The same check as OutingsProvider.setExceptions.
    final everyoneFree = going.every((m) => _reasons.containsKey(m.id));
    final organizer = outing.member(outing.organizerId).name;

    final rows = <Widget>[];
    for (final m in going) {
      if (rows.isNotEmpty) rows.add(Divider(height: 1, color: md.line));
      rows.add(_row(context, outing, m, canEdit));
    }

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Row(
              children: [
                _IconTile(icon: Icons.cake_outlined),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'WHO PAYS 0?',
                    semanticsLabel: 'Who pays 0?',
                    style: context.amountStyle(26),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              canEdit
                  ? 'Their part is split equally between everyone else.'
                  : outing.isOrganizer
                  ? "The bill is closed, so this can't change any more."
                  : 'Only $organizer, the organizer, can change this. Their '
                        'part is split equally between everyone else.',
              style: context.text.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (canEdit) ...[
              _describeIt(context, outing),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'OR CHOOSE YOURSELF',
                semanticsLabel: 'Or choose yourself',
                style: context.overline(),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: md.line),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: Column(children: rows),
              ),
            ),
            if (canEdit) ...[
              if (everyoneFree)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(
                    'At least one person has to pay.',
                    style: context.text.bodyLarge?.copyWith(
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
                child: Text(_saveLabel(_reasons.length)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// "Describe it": a sentence for the AI, then its preview and Apply.
  Widget _describeIt(BuildContext context, Outing outing) {
    final services = context.read<Services>();
    final api = services.backend;
    final md = context.matchDay;
    final suggestion = _suggestion;
    // Only people going can pay 0 (the backend checks this too).
    final found = {
      for (final e
          in suggestion?.exceptions.entries ??
              const <MapEntry<String, String>>[])
        if (outing.goingIds.contains(e.key)) e.key: e.value,
    };
    final muted = context.text.bodyMedium?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (api == null)
          Text(aiOffText(demo: services.isDemo), style: muted)
        else ...[
          TextField(
            controller: _text,
            maxLength: 300,
            minLines: 2,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Who pays 0, and why?',
              hintText: "e.g. It's Omar's birthday, he doesn't pay",
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton.tonal(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, AppSizes.minTouchTarget),
                textStyle: context.amountStyle(15),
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
              style: context.text.bodyLarge?.copyWith(
                color: context.colors.error,
              ),
            ),
          ),
        if (suggestion != null) ...[
          const SizedBox(height: AppSpacing.md),
          Text('Here’s what I understood:', style: context.text.bodyMedium),
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: found.isEmpty ? md.line : context.colors.primary,
                width: found.isEmpty ? 1 : 2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final e in found.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Row(
                      children: [
                        PersonAvatar(
                          name: outing.member(e.key).name,
                          colorIndex: outing.member(e.key).colorIndex,
                          size: 30,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            '${outing.displayName(e.key)} pays 0',
                            style: context.text.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        _Tag(text: e.value, icon: Icons.cake_outlined),
                      ],
                    ),
                  ),
                Text(
                  found.isEmpty
                      ? 'Nobody to mark as paying 0 in that. Choose people '
                            'below.'
                      : suggestion.note ?? 'Suggested:',
                  style: muted,
                ),
                if (found.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        textStyle: context.amountStyle(15),
                      ),
                      onPressed: () => _save(found, note: suggestion.note),
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Apply'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          for (final text in suggestion.ignored)
            Container(
              margin: const EdgeInsets.only(top: AppSpacing.sm),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: md.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          text,
                          style: context.text.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _Tag(
                        text: 'Not applied',
                        icon: Icons.do_not_disturb_on_outlined,
                        neutral: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'I can only set someone to pay 0, not move single dishes '
                    'between people.',
                    style: muted,
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _row(BuildContext context, Outing outing, Member m, bool canEdit) {
    final reason = _reasons[m.id];
    final paid = outing.statusOf(m.id).isSettled;
    final name = outing.displayName(m.id);

    final avatar = PersonAvatar(
      name: m.name,
      colorIndex: m.colorIndex,
      size: 30,
    );
    final status = reason == null ? 'Pays their part' : 'Pays 0 · $reason';
    const padding = EdgeInsetsDirectional.symmetric(horizontal: 14);

    // Rows nobody can change are plain text (a disabled checkbox would make
    // the text too faint to read).
    if (!canEdit || paid) {
      return ListTile(
        contentPadding: padding,
        leading: avatar,
        title: Text(name),
        subtitle: Text(paid ? 'Already paid · $status' : status),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          contentPadding: padding,
          controlAffinity: ListTileControlAffinity.leading,
          secondary: avatar,
          title: Text(name),
          subtitle: Text(status),
          value: reason != null,
          onChanged: (on) => setState(() {
            if (on ?? false) {
              _reasons[m.id] = exceptionReasonChoices.first;
            } else {
              _reasons.remove(m.id);
            }
          }),
        ),
        if (reason != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: 56,
              end: 14,
              bottom: AppSpacing.sm,
            ),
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

/// A 40 dp navy tile with an amber icon.
class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return ExcludeSemantics(
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: md.scoreboard,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 20, color: md.amber),
      ),
    );
  }
}

/// A small tinted tag (icon + word in capitals), amber or neutral.
class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.icon, this.neutral = false});

  final String text;
  final IconData icon;
  final bool neutral;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final background = neutral ? md.fill : md.amberTint;
    final foreground = neutral ? md.muted : md.amberText;
    return Container(
      height: 26,
      padding: const EdgeInsetsDirectional.only(start: 6, end: 9),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: foreground),
          const SizedBox(width: 4),
          Text(
            text.toUpperCase(),
            semanticsLabel: text,
            style: context
                .amountStyle(13, color: foreground, weight: FontWeight.w600)
                .copyWith(letterSpacing: 13 * .06, height: 1),
          ),
        ],
      ),
    );
  }
}
