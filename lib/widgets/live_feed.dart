import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'dashed_line.dart';

/// One row of a [LiveFeed]: "8:41  Sara's hawawshi served".
class LiveFeedEvent {
  const LiveFeedEvent({
    required this.time,
    required this.who,
    required this.what,
  });

  /// Already formatted, e.g. "8:41".
  final String time;

  /// Shown in bold, e.g. "Sara’s" or "You".
  final String who;

  /// The rest of the sentence, e.g. "hawawshi served".
  final String what;
}

/// The live table's feed: time and event rows, newest first, with dashed
/// dividers.
class LiveFeed extends StatelessWidget {
  const LiveFeed({super.key, required this.events});

  final List<LiveFeedEvent> events;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final children = <Widget>[];
    for (var i = 0; i < events.length; i++) {
      if (i > 0) {
        children.add(SizedBox(height: 1, child: DashedLine(color: md.line)));
      }
      final event = events[i];
      children.add(
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 48,
                  child: Text(
                    event.time,
                    style: context.amountStyle(15, color: md.amberText),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: event.who,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(text: ' ${event.what}'),
                      ],
                    ),
                    style: context.text.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}
