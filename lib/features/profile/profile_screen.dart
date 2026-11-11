import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/user_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/theme_mode_provider.dart';
import '../../widgets/person_avatar.dart';
import '../home/points_card.dart';

/// Profile: who you are, your points, and app settings.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final mode = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          Row(
            children: [
              PersonAvatar(name: user.firstName, colorIndex: 0, size: 56),
              const SizedBox(width: AppSpacing.lg),
              Text(user.firstName, style: context.text.headlineSmall),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          PointsCard(points: user.points),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Earn 1 point for every 10 EGP you pay online. Every 100 points '
            'take 10 EGP off a bill.',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: AppSpacing.xl),
          Text('Appearance', style: context.text.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text('System'),
                icon: Icon(Icons.brightness_auto_outlined),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text('Light'),
                icon: Icon(Icons.light_mode_outlined),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                label: Text('Dark'),
                icon: Icon(Icons.dark_mode_outlined),
              ),
            ],
            selected: {mode},
            onSelectionChanged: (s) =>
                ref.read(themeModeProvider.notifier).set(s.first),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'System follows your phone\'s setting.',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: AppSpacing.xl),
          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Sign out'),
              subtitle: const Text(
                'Back to the start, e.g. to try the venue side',
              ),
              onTap: () => context.go(Routes.welcome),
            ),
          ),
          const SizedBox(height: AppSpacing.cardGap),
          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: const Text('Theme preview'),
              subtitle: const Text('For developers: colours and widgets'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(Routes.themePreview),
            ),
          ),
        ],
      ),
    );
  }
}
