import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/user_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/add_friend_dialog.dart';
import '../../widgets/edit_profile_sheet.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/profile_photo_button.dart';
import '../../widgets/state_message.dart';
import '../../widgets/user_load_error.dart';
import '../home/points_card.dart';

export '../../widgets/profile_photo_button.dart'
    show PhotoPicker, pickWithImagePicker;

/// Profile: who you are, your friend code, your points, and app settings.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.pickPhoto = pickWithImagePicker});

  /// How a photo is picked; tests pass a fake.
  final PhotoPicker pickPhoto;

  @override
  Widget build(BuildContext context) {
    final userProvider = context.watch<UserProvider>();
    final user = userProvider.user;
    final mode = context.watch<SettingsProvider>().themeMode;
    final live = !(context.read<AuthProvider?>()?.isDemo ?? true);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            tooltip: 'Edit profile',
            onPressed: () => showEditProfileSheet(context),
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      // Live, the first load: a spinner, not a blank name and 0 points.
      body: userProvider.loading && user.name.isEmpty
          ? const LoadingMessage('Loading your profile')
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                AppSpacing.sm,
                AppSpacing.screen,
                AppSpacing.xl,
              ),
              children: [
                const UserLoadError(),
                Row(
                  children: [
                    PersonAvatar(
                      name: user.name,
                      colorIndex: 0,
                      size: 56,
                      photoUrl: user.photoUrl,
                    ),
                    const SizedBox(width: AppSpacing.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(user.name, style: context.text.headlineSmall),
                          ProfilePhotoButton(pickPhoto: pickPhoto),
                        ],
                      ),
                    ),
                  ],
                ),
                if (user.friendCode case final code?) ...[
                  const SizedBox(height: AppSpacing.xl),
                  FriendCodeCard(
                    code: code,
                    friendCount: userProvider.friends.length,
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                PointsCard(
                  points: userProvider.points,
                  onTap: () => Navigator.pushNamed(context, Routes.rewards),
                ),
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
                      context.read<SettingsProvider>().setThemeMode(s.first),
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
                    subtitle: Text(
                      live && user.email.isNotEmpty
                          ? 'Signed in as ${user.email}'
                          : 'Back to the start, e.g. to try the venue side',
                    ),
                    onTap: () => signOutAndLeave(context),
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
                    onTap: () =>
                        Navigator.pushNamed(context, Routes.themePreview),
                  ),
                ),
              ],
            ),
    );
  }
}

/// "Your friend code": the code to give friends (with Copy), and
/// "Add a friend" to type a friend's code.
class FriendCodeCard extends StatelessWidget {
  const FriendCodeCard({
    super.key,
    required this.code,
    required this.friendCount,
  });

  final String code;
  final int friendCount;

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: code));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Friend code copied.')));
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Your friend code'.toUpperCase(),
              style: context.text.labelSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: Text(
                    code,
                    // Read letter by letter by screen readers.
                    semanticsLabel: code.split('').join(' '),
                    // Plex Sans: CLAUDE.md keeps Plex Mono for money and
                    // dates; the letter spacing keeps the code easy to read.
                    style: context.text.headlineSmall?.copyWith(
                      fontSize: 28,
                      letterSpacing: 3,
                      color: context.colors.primary,
                    ),
                  ),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, AppSizes.minTouchTarget),
                  ),
                  onPressed: () => _copy(context),
                  icon: const Icon(Icons.copy_outlined),
                  label: const Text('Copy'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Friends type this code to add you. Then they can invite you '
              'to their outings.',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(AppSizes.minTouchTarget),
              ),
              onPressed: () => showAddFriendDialog(context),
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Add a friend'),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              switch (friendCount) {
                0 => "You haven't added any friends yet.",
                1 => '1 friend you can invite.',
                _ => '$friendCount friends you can invite.',
              },
              textAlign: TextAlign.center,
              style: context.text.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
