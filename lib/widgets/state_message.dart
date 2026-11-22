import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A note for a list with nothing to show. Used by Home, Outings and
/// Bookings for their empty and error states.
///
/// Without [onRetry] it is the design's empty "state" card: a tinted icon
/// tile, a title and an optional line of text. With [onRetry] it is the
/// red error banner: the icon, the title (and text) and a Retry button.
class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.icon,
    required this.title,
    this.text,
    this.onRetry,
  });

  final IconData icon;
  final String title;
  final String? text;

  /// Shows a Retry button when set.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final onRetry = this.onRetry;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SizedBox(
        width: double.infinity,
        child: onRetry == null
            ? _EmptyCard(icon: icon, title: title, text: text)
            : ErrorBanner(
                icon: icon,
                message: title,
                text: text,
                onRetry: onRetry,
              ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.icon, required this.title, this.text});

  final IconData icon;
  final String title;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final text = this.text;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: scheme.onPrimaryContainer),
            ),
          ),
          const SizedBox(height: 10),
          Text(title, style: context.text.titleMedium),
          if (text != null) ...[
            const SizedBox(height: 4),
            Text(
              text,
              style: context.text.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The design's red "banner": an icon and a message on the error tint,
/// with an optional Retry button under the message. The icon and the words
/// say it is an error, not only the colour.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner({
    super.key,
    required this.message,
    this.icon = Icons.error_outline,
    this.text,
    this.onRetry,
  });

  final String message;
  final IconData icon;
  final String? text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final onSurface = context.colors.onSurface;
    final text = this.text;
    final onRetry = this.onRetry;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: md.errTint,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: md.err),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message,
                    style: context.text.bodyLarge?.copyWith(
                      fontSize: 14,
                      height: 1.4,
                      color: onSurface,
                    ),
                  ),
                  if (text != null)
                    Text(
                      text,
                      style: context.text.bodyMedium?.copyWith(
                        color: onSurface,
                      ),
                    ),
                  if (onRetry != null) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        backgroundColor: context.colors.surfaceContainerLowest,
                        foregroundColor: onSurface,
                        textStyle: context.text.labelLarge?.copyWith(
                          fontSize: 15,
                        ),
                      ),
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh, size: 20),
                      label: const Text('Retry'),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A spinner with a label for screen readers, centred in its space.
class LoadingMessage extends StatelessWidget {
  const LoadingMessage(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Center(
      child: CircularProgressIndicator(
        semanticsLabel: label,
        color: context.colors.primary,
        backgroundColor: context.matchDay.fill,
      ),
    ),
  );
}
