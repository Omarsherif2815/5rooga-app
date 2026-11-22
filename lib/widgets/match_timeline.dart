import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Where one step of a [MatchTimeline] stands.
enum TimelineState { done, now, failed, todo }

/// One segment of a [MatchTimeline].
class TimelineStep {
  const TimelineStep(this.label, this.state);

  final String label;
  final TimelineState state;
}

/// The outing's steps as five segments with a label under each: done is
/// green, now is amber, failed is red, the rest are grey.
///
/// [onScoreboard] is the version inside the navy headers.
class MatchTimeline extends StatelessWidget {
  const MatchTimeline({
    super.key,
    required this.steps,
    this.onScoreboard = false,
  });

  /// The usual five steps (Vote · Order · Deposit · Booked · Bill) with
  /// [current] as "now", the ones before it done, and [failed] (if any)
  /// marked red instead of "now".
  factory MatchTimeline.at(
    int current, {
    Key? key,
    int? failed,
    bool onScoreboard = false,
    List<String> labels = defaultLabels,
  }) {
    return MatchTimeline(
      key: key,
      onScoreboard: onScoreboard,
      steps: [
        for (var i = 0; i < labels.length; i++)
          TimelineStep(
            labels[i],
            i == failed
                ? TimelineState.failed
                : i < current
                ? TimelineState.done
                : i == current
                ? TimelineState.now
                : TimelineState.todo,
          ),
      ],
    );
  }

  static const defaultLabels = ['Vote', 'Order', 'Deposit', 'Booked', 'Bill'];

  final List<TimelineStep> steps;
  final bool onScoreboard;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final scheme = context.colors;
    final nowIndex = steps.indexWhere(
      (s) => s.state == TimelineState.now || s.state == TimelineState.failed,
    );
    final summary = nowIndex < 0
        ? steps.every((s) => s.state == TimelineState.done)
              ? 'All steps done'
              : 'Not started'
        : 'Step ${nowIndex + 1} of ${steps.length}: ${steps[nowIndex].label}'
              '${steps[nowIndex].state == TimelineState.failed ? ', failed' : ''}';

    return Semantics(
      label: summary,
      container: true,
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < steps.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(child: _segment(context, steps[i], md, scheme)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _segment(
    BuildContext context,
    TimelineStep step,
    MatchDayColors md,
    ColorScheme scheme,
  ) {
    final (Color bar, Color label) = onScoreboard
        ? switch (step.state) {
            TimelineState.done => (const Color(0xFF6FC29A), md.onScoreboard),
            TimelineState.now => (md.amber, md.amber),
            TimelineState.failed => (md.err, md.err),
            TimelineState.todo => (
              Colors.white.withValues(alpha: .12),
              md.scoreboardMuted,
            ),
          }
        : switch (step.state) {
            TimelineState.done => (scheme.primary, scheme.onSurface),
            TimelineState.now => (md.amber, scheme.onSurface),
            TimelineState.failed => (md.err, md.err),
            TimelineState.todo => (md.fill, md.muted),
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 8,
          decoration: BoxDecoration(
            color: bar,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          step.label.toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context
              .amountStyle(12, color: label, weight: FontWeight.w600)
              .copyWith(letterSpacing: 12 * .08),
        ),
      ],
    );
  }
}
