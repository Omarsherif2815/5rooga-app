import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/user_provider.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';

/// "Couldn't load your profile" with Retry, shown on Home and Profile when
/// [UserProvider.load] failed (e.g. offline at startup). Until then the
/// name is empty and the points read 0, so the user is told why. Nothing
/// is shown otherwise (and never in demo mode).
class UserLoadError extends StatelessWidget {
  const UserLoadError({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>();
    if (user.loadError == null || user.loading) return const SizedBox.shrink();
    final md = context.matchDay;
    // The design's warning banner: tinted, radius 12, no border.
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Card(
        margin: EdgeInsets.zero,
        color: md.warnTint,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            14,
            AppSpacing.xs,
            AppSpacing.xs,
            AppSpacing.xs,
          ),
          child: Row(
            children: [
              Icon(Icons.cloud_off_outlined, color: md.warn),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  "Couldn't load your profile and points. Check your "
                  'connection.',
                  style: context.text.bodyMedium?.copyWith(
                    color: context.colors.onSurface,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: md.warn,
                  minimumSize: const Size(
                    AppSizes.minTouchTarget,
                    AppSizes.minTouchTarget,
                  ),
                ),
                onPressed: user.load,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
