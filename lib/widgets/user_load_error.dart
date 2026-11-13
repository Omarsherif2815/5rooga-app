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
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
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
              Icon(Icons.cloud_off_outlined, color: colors.onWarningContainer),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  "Couldn't load your profile and points. Check your "
                  'connection.',
                  style: context.text.bodyMedium?.copyWith(
                    color: colors.onWarningContainer,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: colors.onWarningContainer,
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
