import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../providers/outings_provider.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';

/// Shows a page about one outing only while that outing is loaded.
///
/// A `StreamProvider<Outing?>` fed by [OutingsProvider.watch] gives the
/// outing to [builder]'s subtree (`context.watch<Outing?>()`), and every
/// change arrives through it. [OutingsProvider] stays the one source of
/// truth, so the page's widgets can keep calling `byId(outingId)`: they are
/// only built while the outing is there.
///
/// An outing that isn't loaded (e.g. opened from a notification before the
/// list loaded) shows a spinner while it is read, then "This outing is no
/// longer available" if it doesn't exist or can't be read. One that goes
/// away while open (deleted, or the user was taken out) shows the same.
class LiveOuting extends StatelessWidget {
  const LiveOuting({
    super.key,
    required this.outingId,
    required this.builder,
    this.title = 'Outing',
  });

  final String outingId;
  final WidgetBuilder builder;

  /// The app bar title while the outing is loading or gone.
  final String title;

  @override
  Widget build(BuildContext context) {
    final outings = context.read<OutingsProvider>();
    return StreamProvider<Outing?>(
      create: (_) => outings.watch(outingId),
      initialData: outings.tryById(outingId),
      catchError: (_, _) => null,
      builder: (context, _) {
        final outing = context.watch<Outing?>();
        // Checked on the provider too: the stream's next value comes a
        // moment after the provider changed, and the page must never be
        // built for an outing that has just gone.
        final loaded = context.select<OutingsProvider, bool>(
          (p) => p.tryById(outingId) != null,
        );
        if (outing == null || !loaded) {
          return _LoadingOrGone(outingId: outingId, title: title);
        }
        return builder(context);
      },
    );
  }
}

/// A spinner while the outing is being read, then a short note that it is
/// gone (with "Try again" in live mode, e.g. after being offline).
class _LoadingOrGone extends StatefulWidget {
  const _LoadingOrGone({required this.outingId, required this.title});

  final String outingId;
  final String title;

  @override
  State<_LoadingOrGone> createState() => _LoadingOrGoneState();
}

class _LoadingOrGoneState extends State<_LoadingOrGone> {
  void _tryAgain() {
    unawaited(context.read<OutingsProvider>().fetch(widget.outingId));
    // The read has started: show the spinner.
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final loading = context.select<OutingsProvider, bool>(
      (p) => p.isFetching(widget.outingId),
    );
    final live = context.select<OutingsProvider, bool>((p) => p.isLive);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.screen),
          child: loading
              ? const CircularProgressIndicator(
                  semanticsLabel: 'Loading the outing',
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.event_busy_outlined,
                      size: 40,
                      color: context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'This outing is no longer available',
                      textAlign: TextAlign.center,
                      style: context.text.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      "It may have been removed, or you're no longer in it.",
                      textAlign: TextAlign.center,
                      style: context.text.bodyMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    if (live) ...[
                      const SizedBox(height: AppSpacing.xl),
                      FilledButton.tonal(
                        onPressed: _tryAgain,
                        child: const Text('Try again'),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}
