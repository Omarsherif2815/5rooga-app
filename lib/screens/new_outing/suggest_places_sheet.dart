import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/venues_provider.dart';
import '../../services/backend_api.dart';
import '../../services/services.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/venue_icon.dart';

/// Shown when the AI couldn't answer (timeout, no connection, server error).
const suggestFailedText = "Couldn't suggest places right now.";

/// Shown when the backend (or its Gemini key) isn't set up yet.
const suggestNotSetUpText = "AI suggestions aren't set up yet.";

/// "Suggest places" on New outing: the member describes what the group
/// wants, the AI on our backend picks up to 3 of our venues with a reason
/// each, and the member ticks the ones to add. Returns the venues to add,
/// or null when the member picks places themselves.
Future<List<Venue>?> showSuggestPlacesSheet(
  BuildContext context, {
  required int groupSize,
}) {
  return showModalBottomSheet<List<Venue>>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _SuggestPlacesSheet(groupSize: groupSize),
  );
}

class _SuggestPlacesSheet extends StatefulWidget {
  const _SuggestPlacesSheet({required this.groupSize});

  final int groupSize;

  @override
  State<_SuggestPlacesSheet> createState() => _SuggestPlacesSheetState();
}

class _SuggestPlacesSheetState extends State<_SuggestPlacesSheet> {
  final _text = TextEditingController();
  var _asking = false;
  String? _message;

  /// The AI's picks that the app knows (venue + reason), best first.
  List<(Venue, String)>? _suggestions;

  /// The ticked suggestions (all of them at first).
  final _chosen = <String>{};

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _ask(BackendApi api) async {
    final text = _text.text.trim();
    if (text.isEmpty) {
      setState(() => _message = 'Write what you feel like first.');
      return;
    }
    setState(() {
      _asking = true;
      _message = null;
      _suggestions = null;
    });
    Map<String, String>? answer;
    String? message;
    try {
      answer = await api.venueSuggestions(
        prompt: text,
        groupSize: widget.groupSize,
      );
    } on BackendException catch (e) {
      final notSetUp = e.code == 'AI_NOT_SET_UP' || e.code == 'NOT_SET_UP';
      message = notSetUp ? suggestNotSetUpText : suggestFailedText;
    } catch (_) {
      // Timeout or no connection.
      message = suggestFailedText;
    }
    if (!mounted) return;
    // Keep only venues this app has loaded (the backend checks ids too).
    final venues = context.read<VenuesProvider>().venues;
    final found = [
      for (final e in (answer ?? {}).entries)
        for (final v in venues)
          if (v.id == e.key) (v, e.value),
    ];
    setState(() {
      _asking = false;
      _message = answer != null && found.isEmpty
          ? 'No place in our list fits that. Try other words.'
          : message;
      _suggestions = answer == null ? null : found;
      _chosen
        ..clear()
        ..addAll(found.map((s) => s.$1.id));
    });
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<Services>().backend;
    final suggestions = _suggestions ?? const [];

    return SafeArea(
      child: Padding(
        // Keeps the text field above the keyboard.
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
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
            Text('Suggest places', style: context.text.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Say what the group feels like and the AI picks up to 3 of '
              'our places.',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            if (api == null)
              Text(suggestNotSetUpText, style: context.text.bodyMedium)
            else ...[
              TextField(
                controller: _text,
                maxLength: 300,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'What do you feel like?',
                  hintText: 'e.g. Something active and cheap near Zamalek',
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, AppSizes.minTouchTarget),
                  ),
                  onPressed: _asking ? null : () => _ask(api),
                  child: Text(_asking ? 'Thinking…' : 'Suggest'),
                ),
              ),
            ],
            if (_message case final message?)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(
                  message,
                  style: context.text.bodyMedium?.copyWith(
                    color: context.colors.error,
                  ),
                ),
              ),
            for (final (venue, reason) in suggestions)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _chosen.contains(venue.id),
                onChanged: (on) => setState(() {
                  on == true ? _chosen.add(venue.id) : _chosen.remove(venue.id);
                }),
                secondary: Icon(venueIcon(venue.kind)),
                title: Text(venue.name),
                subtitle: Text(reason.isEmpty ? venue.area : reason),
              ),
            const SizedBox(height: AppSpacing.md),
            if (suggestions.isNotEmpty)
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
                ),
                onPressed: _chosen.isEmpty
                    ? null
                    : () => Navigator.pop(context, [
                        for (final (venue, _) in suggestions)
                          if (_chosen.contains(venue.id)) venue,
                      ]),
                child: const Text('Add to places'),
              ),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(AppSizes.minTouchTarget),
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('Pick places yourself'),
            ),
          ],
        ),
      ),
    );
  }
}
