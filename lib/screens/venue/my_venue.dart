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
    final colors = context.appColors;
    final failed = !venues.loading;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Card(
        color: colors.warningContainer,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.sm,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Icon(
                failed ? Icons.cloud_off_outlined : Icons.sync,
                color: colors.onWarningContainer,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Text(
                    failed
                        ? 'Offline. This is the copy saved on your phone. '
                              'You can make changes once it loads.'
                        : 'Loading the latest copy. You can make changes '
                              'once it loads.',
                    style: context.text.bodyMedium?.copyWith(
                      color: colors.onWarningContainer,
                    ),
                  ),
                ),
              ),
              if (failed)
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: colors.onWarningContainer,
                    minimumSize: const Size(
                      AppSizes.minTouchTarget,
                      AppSizes.minTouchTarget,
                    ),
                  ),
                  onPressed: venues.load,
                  child: const Text('Retry'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown on a venue page while the manager's venue isn't in the venues list
/// yet: still loading after startup, or the load failed or finished without
/// it (both with Retry, so the page never spins forever).
class VenueNotLoaded extends StatelessWidget {
  const VenueNotLoaded({super.key, required this.title});

  /// The page's app bar title, e.g. "Bookings".
  final String title;

  @override
  Widget build(BuildContext context) {
    final venues = context.watch<VenuesProvider>();
    final failed =
        !venues.loading && (venues.loadError != null || venues.loaded);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.screen),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (failed) ...[
                Text(
                  venues.loadError != null
                      ? "Couldn't load your venue. Check your connection."
                      : "Couldn't find your venue. Try again.",
                  textAlign: TextAlign.center,
                  style: context.text.bodyLarge,
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton.tonal(
                  onPressed: venues.load,
                  child: const Text('Retry'),
                ),
              ] else ...[
                const CircularProgressIndicator(),
                const SizedBox(height: AppSpacing.lg),
                Text('Loading your venue…', style: context.text.bodyLarge),
              ],
              const SizedBox(height: AppSpacing.xl),
              TextButton(
                onPressed: () => signOutAndLeave(context),
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
