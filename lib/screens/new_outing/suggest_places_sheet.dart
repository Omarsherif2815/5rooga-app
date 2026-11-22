import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/venues_provider.dart';
import '../../services/backend_api.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../explore/explore_screen.dart';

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
    backgroundColor: context.colors.surfaceContainerLowest,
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

  /// "Write what you feel like first." under the field.
  String? _fieldError;

  /// Why the request failed (no connection, timeout...), with Retry.
  String? _error;

  /// The AI answered, but with none of our places.
  var _noMatch = false;

  /// What the member asked last, shown as a speech bubble.
  String? _asked;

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
      setState(() => _fieldError = 'Write what you feel like first.');
      return;
    }
    setState(() {
      _asking = true;
      _asked = text;
      _fieldError = null;
      _error = null;
      _noMatch = false;
      _suggestions = null;
    });
    Map<String, String>? answer;
    String? message;
    try {
      answer = await api.venueSuggestions(
        prompt: text,
        groupSize: widget.groupSize,
      );
    } catch (e) {
      message = aiErrorText(e);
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
      _noMatch = answer != null && found.isEmpty;
      _error = message;
      _suggestions = answer == null ? null : found;
      _chosen
        ..clear()
        ..addAll(found.map((s) => s.$1.id));
    });
  }

  @override
  Widget build(BuildContext context) {
    final services = context.read<Services>();
    final api = services.backend;
    final suggestions = _suggestions ?? const [];
    final md = context.matchDay;
    final muted = context.colors.onSurfaceVariant;
    final asked = _asked;
    final error = _error;
    final chosen = _chosen.length;

    return SafeArea(
      child: Padding(
        // Keeps the text field above the keyboard.
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 20),
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: md.scoreboard,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.lightbulb_outline, color: md.amber),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'SUGGEST PLACES',
                      semanticsLabel: 'Suggest places',
                      style: context.amountStyle(26),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Say what the group feels like and the AI picks up to 3 of '
              'our places.',
              style: context.text.bodyMedium?.copyWith(color: muted),
            ),
            const SizedBox(height: 12),
            if (api == null)
              Text(
                aiOffText(demo: services.isDemo),
                style: context.text.bodyLarge,
              )
            else ...[
              TextField(
                controller: _text,
                maxLength: 300,
                minLines: 1,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'What do you feel like?',
                  hintText: 'e.g. Something active and cheap near Zamalek',
                  errorText: _fieldError,
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: _asking ? null : () => _ask(api),
                  child: Text(_asking ? 'Thinking…' : 'Suggest'),
                ),
              ),
            ],
            if (asked != null) ...[const SizedBox(height: 12), _Bubble(asked)],
            if (_asking) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  'Checking our places for ${widget.groupSize} of you…',
                  style: context.text.bodyMedium?.copyWith(color: muted),
                ),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < 2; i++) ...[
                Container(
                  height: 58,
                  decoration: BoxDecoration(
                    color: md.fill,
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ],
            if (_noMatch) ...[
              const SizedBox(height: 12),
              Text(
                'No place in our list fits that. Try other words.',
                style: context.text.bodyLarge,
              ),
            ],
            if (error != null && api != null) ...[
              const SizedBox(height: 12),
              _ErrorBanner(
                text: error,
                onRetry: _asking ? null : () => _ask(api),
              ),
            ],
            if (suggestions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'For ${widget.groupSize} of you.',
                style: context.text.bodyMedium,
              ),
              for (final (venue, reason) in suggestions) ...[
                const SizedBox(height: 10),
                _PickCard(
                  venue: venue,
                  reason: reason.isEmpty ? venue.area : reason,
                  picked: _chosen.contains(venue.id),
                  onChanged: (on) => setState(() {
                    on ? _chosen.add(venue.id) : _chosen.remove(venue.id);
                  }),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'Prices are the average dish, in EGP.',
                style: context.text.bodySmall?.copyWith(
                  color: muted,
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (suggestions.isNotEmpty)
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: chosen == 0
                    ? null
                    : () => Navigator.pop(context, [
                        for (final (venue, _) in suggestions)
                          if (_chosen.contains(venue.id)) venue,
                      ]),
                child: Text(
                  chosen == 0 ? 'Add to places' : 'Add $chosen to places',
                ),
              ),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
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

/// What the member asked, as a navy speech bubble on the end side.
class _Bubble extends StatelessWidget {
  const _Bubble(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: FractionallySizedBox(
        widthFactor: .85,
        alignment: AlignmentDirectional.centerEnd,
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: md.scoreboard,
              borderRadius: const BorderRadiusDirectional.only(
                topStart: Radius.circular(14),
                topEnd: Radius.circular(14),
                bottomStart: Radius.circular(14),
                bottomEnd: Radius.circular(4),
              ),
            ),
            child: Text(
              text,
              style: context.text.bodyLarge?.copyWith(
                color: md.onScoreboard,
                fontSize: 14,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One suggestion to tick: a checkbox, the name in caps with the average
/// dish in amber, and the AI's reason.
class _PickCard extends StatelessWidget {
  const _PickCard({
    required this.venue,
    required this.reason,
    required this.picked,
    required this.onChanged,
  });

  final Venue venue;
  final String reason;
  final bool picked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final colors = context.colors;
    final average = averageDish(venue);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: picked
          ? BorderSide(color: colors.primary, width: 2)
          : BorderSide(color: colors.outlineVariant, width: 1.5),
    );
    return MergeSemantics(
      child: Material(
        color: colors.surfaceContainerLowest,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: () => onChanged(!picked),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: picked,
                  onChanged: (on) => onChanged(on == true),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(top: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                venue.name.toUpperCase(),
                                semanticsLabel: venue.name,
                                style: context
                                    .amountStyle(19)
                                    .copyWith(height: 1.05),
                              ),
                            ),
                            if (average != null)
                              Text(
                                '≈ ${average.formatNumber()}',
                                semanticsLabel:
                                    'About ${average.format()} a dish',
                                style: context.amountStyle(
                                  17,
                                  color: md.amberText,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(reason, style: context.text.bodyMedium),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Couldn't reach suggestions" style note, with Retry.
class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.text, required this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: md.errTint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.cloud_off_outlined, size: 20, color: md.err),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text, style: context.text.bodyLarge),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: onRetry,
                    child: const Text('Retry'),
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
