import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';

/// The outing's steps (e.g. Vote → Order → Request → Deposits → Booked → Bill), with
/// the current one highlighted. Only the steps that apply are shown.
///
/// Each step says its state in words for screen readers ("done",
/// "current step", "not started"), so colour is never the only signal.
class OutingSteps extends StatelessWidget {
  const OutingSteps({
    super.key,
    required this.stages,
    required this.current,
    this.tappable = const {},
    this.onStepTap,
  });

  /// The steps that apply to this outing, in order.
  final List<OutingStage> stages;
  final OutingStage current;

  /// Steps that open something when tapped.
  final Set<OutingStage> tappable;

  /// Called when one of the [tappable] steps is tapped.
  final void Function(OutingStage stage)? onStepTap;

  @override
  Widget build(BuildContext context) {
    final currentIndex = stages.indexOf(current);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            for (var i = 0; i < stages.length; i++)
              Expanded(
                child: _Step(
                  stage: stages[i],
                  index: i,
                  currentIndex: currentIndex,
                  count: stages.length,
                  isFirst: i == 0,
                  isLast: i == stages.length - 1,
                  onTap: onStepTap != null && tappable.contains(stages[i])
                      ? () => onStepTap!(stages[i])
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.stage,
    required this.index,
    required this.currentIndex,
    required this.count,
    required this.isFirst,
    required this.isLast,
    required this.onTap,
  });

  final OutingStage stage;
  final int index;
  final int currentIndex;
  final int count;
  final bool isFirst;
  final bool isLast;
  final VoidCallback? onTap;

  static const double _circle = 28;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final isDone = index < currentIndex;
    final isCurrent = index == currentIndex;

    // A line runs from the middle of each step to the next one. The half
    // on each side is "done" when it leads up to a reached step.
    Widget line({required bool visible, required bool done}) => Expanded(
      child: Container(
        height: 2,
        color: !visible
            ? Colors.transparent
            : done
            ? scheme.primary
            : scheme.outlineVariant,
      ),
    );

    final Widget circle;
    if (isDone) {
      circle = Container(
        width: _circle,
        height: _circle,
        decoration: BoxDecoration(
          color: scheme.primary,
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.check, size: 18, color: scheme.onPrimary),
      );
    } else if (isCurrent) {
      circle = Container(
        width: _circle,
        height: _circle,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          shape: BoxShape.circle,
          border: Border.all(color: scheme.primary, width: 2),
        ),
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: scheme.primary,
            shape: BoxShape.circle,
          ),
        ),
      );
    } else {
      circle = Container(
        width: _circle,
        height: _circle,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: scheme.outline, width: 2),
        ),
      );
    }

    final state = isDone
        ? 'done'
        : isCurrent
        ? 'current step'
        : 'not started';

    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              line(visible: !isFirst, done: index <= currentIndex),
              circle,
              line(visible: !isLast, done: index < currentIndex),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          // Up to six steps share a narrow phone's width, so a long label
          // shrinks a little instead of breaking in the middle of the word.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              stage.label,
              style: isCurrent
                  ? context.text.bodyMedium?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    )
                  : context.text.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
            ),
          ),
        ],
      ),
    );

    return Semantics(
      label:
          'Step ${index + 1} of $count, '
          '${stage.label}, $state',
      button: onTap != null,
      container: true,
      excludeSemantics: true,
      child: onTap == null
          ? content
          : InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppRadius.control),
              child: content,
            ),
    );
  }
}
