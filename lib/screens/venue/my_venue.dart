import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/user_provider.dart';
import '../../providers/venues_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';

/// The id of the venue the signed-in manager runs.
///
/// Signed in for real, it is the session's venue (the one the route guards
/// use, known from the first frame), else the profile's. The demo (and a
/// test without an AuthProvider) runs [managedVenueId], Café Nile. A live
/// manager is never shown the demo venue: with no venue at all the id is
/// empty, which no venue has, so the page shows [VenueNotLoaded].
String myVenueId(BuildContext context) {
  final userVenue = context.watch<UserProvider>().user.venueId;
  final auth = context.watch<AuthProvider?>();
  if (auth == null || auth.isDemo) return userVenue ?? managedVenueId;
  return auth.session?.venueId ?? userVenue ?? '';
}

/// A big condensed capitals page title ("BOOKINGS", "MENU"). Screen readers
/// hear the normal case.
class VenueTitle extends StatelessWidget {
  const VenueTitle(this.text, {super.key, this.size = 38, this.color});

  final String text;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        semanticsLabel: text,
        style: context.amountStyle(size, color: color).copyWith(height: 1),
      ),
    );
  }
}

/// A caps label above a group ("RULES FOR GUESTS"). Write [text] in normal
/// case; it is shown in capitals.
class VenueOverline extends StatelessWidget {
  const VenueOverline(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        semanticsLabel: text,
        style: context.overline(color: color),
      ),
    );
  }
}

/// The tone of a [VenueBanner] or a [VenueTag].
enum VenueTone { muted, warn, error, amber }

/// A small tinted tag: optional icon + a word in condensed capitals (the
/// design's `.st` chip), for things [StatusChip] has no status for, like
/// "New request" or "2 cash payments to confirm".
class VenueTag extends StatelessWidget {
  const VenueTag(this.text, {super.key, required this.tone, this.icon});

  final String text;
  final VenueTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final (Color background, Color foreground) = switch (tone) {
      // Amber with dark ink, in both themes.
      VenueTone.amber => (md.amber, MatchDayColors.ink),
      VenueTone.warn => (md.warnTint, md.warn),
      VenueTone.error => (md.errTint, md.err),
      VenueTone.muted => (md.fill, md.muted),
    };
    final icon = this.icon;
    return Container(
      height: 26,
      padding: EdgeInsetsDirectional.only(start: icon == null ? 9 : 6, end: 9),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: foreground),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text.toUpperCase(),
              semanticsLabel: text,
              overflow: TextOverflow.ellipsis,
              style: context.amountStyle(
                13,
                color: foreground,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A tinted note with an icon (the design's `.banner`), and an optional
/// action under the text.
class VenueBanner extends StatelessWidget {
  const VenueBanner({
    super.key,
    required this.icon,
    required this.text,
    this.tone = VenueTone.muted,
    this.action,
    this.alert = false,
  });

  final IconData icon;
  final String text;
  final VenueTone tone;
  final Widget? action;

  /// Read out at once by screen readers (errors).
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final (Color background, Color iconColor) = switch (tone) {
      VenueTone.muted => (md.fill, context.colors.onSurfaceVariant),
      VenueTone.warn => (md.warnTint, md.warn),
      VenueTone.error => (md.errTint, md.err),
      VenueTone.amber => (md.amberTint, md.amberText),
    };
    final action = this.action;
    return Semantics(
      liveRegion: alert,
      container: true,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: iconColor),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    style: context.text.bodyMedium?.copyWith(fontSize: 14),
                  ),
                  if (action != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    action,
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

/// Three numbers side by side on the scoreboard, with thin dividers. A
/// highlighted value is amber.
class VenueKpiStrip extends StatelessWidget {
  const VenueKpiStrip({super.key, required this.cells});

  final List<(String label, String value, bool amber)> cells;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final line = BorderSide(color: md.onScoreboard.withValues(alpha: .1));
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(top: line)),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, (label, value, amber)) in cells.indexed)
              Expanded(
                child: MergeSemantics(
                  child: Container(
                    decoration: BoxDecoration(
                      border: i == 0 ? null : BorderDirectional(start: line),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label.toUpperCase(),
                          semanticsLabel: label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.overline(color: md.scoreboardMuted),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          value,
                          style: context.amountStyle(
                            26,
                            color: amber ? md.amber : md.onScoreboard,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Above a manager's page while the venue shown is the copy kept on the
/// phone, not the database's ([VenuesProvider.canEdit] is false): says that
/// changes are off until it loads, with Retry once the load has failed.
/// Editing that copy could undo newer changes (each menu save replaces the
/// whole menu). Shows nothing once the venue can be edited.
class VenueReadOnlyNote extends StatelessWidget {
  const VenueReadOnlyNote({super.key});

  @override
  Widget build(BuildContext context) {
    final venues = context.watch<VenuesProvider>();
    if (venues.canEdit) return const SizedBox.shrink();
    final failed = !venues.loading;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: VenueBanner(
        tone: VenueTone.warn,
        icon: failed ? Icons.cloud_off_outlined : Icons.sync,
        text: failed
            ? 'Offline. This is the copy saved on your phone. '
                  'You can make changes once it loads.'
            : 'Loading the latest copy. You can make changes '
                  'once it loads.',
        action: failed
            ? TextButton.icon(
                style: TextButton.styleFrom(
                  minimumSize: const Size(
                    AppSizes.minTouchTarget,
                    AppSizes.minTouchTarget,
                  ),
                ),
                onPressed: venues.load,
                icon: const Icon(Icons.refresh, size: 20),
                label: const Text('Retry'),
              )
            : null,
      ),
    );
  }
}

/// Shown on a venue page while the manager's venue isn't in the venues list
/// yet: still loading after startup, or the load failed or finished without
/// it (both with Retry, so the page never spins forever).
class VenueNotLoaded extends StatelessWidget {
  const VenueNotLoaded({super.key, required this.title});

  /// The page's title, e.g. "Bookings".
  final String title;

  @override
  Widget build(BuildContext context) {
    final venues = context.watch<VenuesProvider>();
    final failed =
        !venues.loading && (venues.loadError != null || venues.loaded);
    return Scaffold(
      appBar: AppBar(toolbarHeight: 64, title: VenueTitle(title, size: 30)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (failed) ...[
                Icon(
                  Icons.cloud_off_outlined,
                  size: 32,
                  color: context.colors.onSurfaceVariant,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  venues.loadError != null
                      ? "Couldn't load your venue. Check your connection."
                      : "Couldn't find your venue. Try again.",
                  textAlign: TextAlign.center,
                  style: context.text.bodyLarge,
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton(
                  onPressed: venues.load,
                  child: const Text('Retry'),
                ),
              ] else ...[
                const CircularProgressIndicator(),
                const SizedBox(height: AppSpacing.lg),
                Text('Loading your venue…', style: context.text.bodyLarge),
              ],
              const SizedBox(height: AppSpacing.xl),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.error,
                ),
                onPressed: () => signOutAndLeave(context),
                icon: const Icon(Icons.logout),
                label: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
