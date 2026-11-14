import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';

/// Asks "are you sure?" before something that moves money.
///
/// Shows [title], a few label/value [lines] (values in Mono, since they are
/// amounts), and [cancelLabel] / [confirmLabel]. Returns true when
/// confirmed.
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
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          0,
          AppSpacing.screen,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: context.text.titleLarge),
            const SizedBox(height: AppSpacing.md),
            for (final (label, value) in lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: MergeSemantics(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: context.text.bodyMedium?.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Text(value, style: context.amountStyle(15)),
                    ],
                  ),
                ),
              ),
            if (note != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(note, style: context.text.bodySmall),
            ],
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
                    ),
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(cancelLabel),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(confirmLabel),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
