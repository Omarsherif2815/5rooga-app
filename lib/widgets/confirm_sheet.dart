import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';

/// Asks "are you sure?" before something that moves money.
///
/// Shows [title], a few label/value [lines] (values in condensed figures,
/// since they are amounts) with dotted leaders, and [cancelLabel] /
/// [confirmLabel]. Returns true when confirmed.
Future<bool> showConfirmSheet(
  BuildContext context, {
  required String title,
  required List<(String, String)> lines,
  required String confirmLabel,
  String? note,
  String cancelLabel = 'Cancel',
}) async {
  final result = await showChoiceSheet(
    context,
    title: title,
    lines: lines,
    confirmLabel: confirmLabel,
    note: note,
    cancelLabel: cancelLabel,
  );
  return result ?? false;
}

/// [showConfirmSheet] for a real choice between two answers: true for
/// [confirmLabel], false for [cancelLabel], null when the sheet is closed
/// without an answer.
Future<bool?> showChoiceSheet(
  BuildContext context, {
  required String title,
  required List<(String, String)> lines,
  required String confirmLabel,
  required String cancelLabel,
  String? note,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: context.colors.surfaceContainerLowest,
    builder: (context) {
      final md = context.matchDay;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: context.amountStyle(26).copyWith(height: 1.1)),
              if (lines.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: md.line),
                  ),
                  child: Column(
                    children: [
                      for (final (label, value) in lines)
                        _Line(label: label, value: value),
                    ],
                  ),
                ),
              ],
              if (note != null) ...[
                const SizedBox(height: AppSpacing.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 18,
                      color: context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        note,
                        style: context.text.bodyMedium?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(
                          AppSizes.buttonHeight,
                        ),
                      ),
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(cancelLabel, textAlign: TextAlign.center),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(
                          AppSizes.buttonHeight,
                        ),
                      ),
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(confirmLabel, textAlign: TextAlign.center),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// One label/value line with dotted leaders between them.
class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final style = context
        .amountStyle(17, weight: FontWeight.w600)
        .copyWith(height: 1.5);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Long labels wrap instead of pushing the amount out.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Text(
                label,
                style: context.text.bodyLarge?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 7),
                child: ExcludeSemantics(child: _Dots(color: md.line)),
              ),
            ),
            Text(value, style: style),
          ],
        ),
      ),
    );
  }
}

/// A dotted line that fills its width.
class _Dots extends StatelessWidget {
  const _Dots({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = (constraints.maxWidth / 4).floor().clamp(0, 400);
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            count,
            (_) => Container(
              width: 2,
              height: 2,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ),
        );
      },
    );
  }
}
