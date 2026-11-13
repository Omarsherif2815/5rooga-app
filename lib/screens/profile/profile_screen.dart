import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/user_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/change_password_sheet.dart';
import '../../widgets/edit_profile_sheet.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/profile_photo_button.dart';
import '../../widgets/state_message.dart';
import '../../widgets/user_load_error.dart';
import '../home/points_card.dart';

export '../../widgets/profile_photo_button.dart'
    show PhotoPicker, pickWithImagePicker;

/// The app version shown under About (keep it the same as `version:` in
/// pubspec.yaml).
const appVersion = '1.0.0';

/// Profile: a header card (photo, name, @username, member since), the
/// points card, then the Account, Friends, Rewards and About sections and
/// Sign out.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.pickPhoto = pickWithImagePicker});

  /// How a photo is picked; tests pass a fake.
  final PhotoPicker pickPhoto;

  @override
  Widget build(BuildContext context) {
    final userProvider = context.watch<UserProvider>();
    final user = userProvider.user;
    final live = !(context.read<AuthProvider?>()?.isDemo ?? true);
    const gap = SizedBox(height: AppSpacing.xl);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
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
                _HeaderCard(pickPhoto: pickPhoto),
                const SizedBox(height: AppSpacing.cardGap),
                PointsCard(
                  points: userProvider.points,
                  onTap: () => Navigator.pushNamed(context, Routes.rewards),
                ),
                gap,
                const _SectionTitle('Account'),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: const Text('Edit profile'),
                        subtitle: const Text('Name, phone, favourite places'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => showEditProfileSheet(context),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.lock_outline),
                        title: const Text('Change password'),
                        subtitle: Text(
                          live && user.email.isNotEmpty
                              ? user.email
                              : 'Needs an account (not in the demo)',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => showChangePasswordSheet(context),
                      ),
                    ],
                  ),
                ),
                if (!user.isManager) ...[
                  gap,
                  const _SectionTitle('Friends'),
                  const FriendsRow(),
                ],
                gap,
                const _SectionTitle('Rewards'),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: const Icon(Icons.workspace_premium_outlined),
                    title: const Text('Points history'),
                    subtitle: const Text(
                      'Earn 1 point for every 10 EGP you pay online. Every '
                      '100 points take 10 EGP off a bill.',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.pushNamed(context, Routes.rewards),
                  ),
                ),
                gap,
                const _SectionTitle('About'),
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.info_outline),
                    title: Text('5rooga'),
                    subtitle: Text(
                      'Version $appVersion · Split the bill with friends',
                    ),
                  ),
                ),
                gap,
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
              ],
            ),
    );
  }
}

/// The top card: photo, name, @username and "Member since".
class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.pickPhoto});

  final PhotoPicker pickPhoto;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>().user;
    final muted = context.colors.onSurfaceVariant;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            PersonAvatar(
              name: user.name,
              colorIndex: 0,
              size: 64,
              photoUrl: user.photoUrl,
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(user.name, style: context.text.headlineSmall),
                  if (user.username case final username?)
                    Text(
                      '@$username',
                      style: context.text.bodyMedium?.copyWith(color: muted),
                    ),
                  if (user.createdAt case final since?)
                    Text(
                      'Member since ${DateFormat('MMMM y').format(since)}',
                      style: context.text.bodySmall?.copyWith(color: muted),
                    ),
                  ProfilePhotoButton(pickPhoto: pickPhoto),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A section title above a group of rows, e.g. "ACCOUNT".
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.xs,
        bottom: AppSpacing.sm,
      ),
      child: Semantics(
        header: true,
        child: Text(
          title.toUpperCase(),
          style: context.text.labelSmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// The "Friends" row: how many friends and requests; opens Friends.
class FriendsRow extends StatefulWidget {
  const FriendsRow({super.key});

  @override
  State<FriendsRow> createState() => _FriendsRowState();
}

class _FriendsRowState extends State<FriendsRow> {
  @override
  void initState() {
    super.initState();
    // A request may have arrived since sign-in.
    context.read<UserProvider>().refreshFriends();
  }

  @override
  Widget build(BuildContext context) {
    final users = context.watch<UserProvider>();
    final requests = users.requests.length;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: const Icon(Icons.group_outlined),
        title: const Text('Friends'),
        subtitle: Text(
          [
            switch (users.friends.length) {
              1 => '1 friend',
              final n => '$n friends',
            },
            if (requests == 1) '1 request',
            if (requests > 1) '$requests requests',
          ].join(' · '),
        ),
        trailing: requests == 0
            ? const Icon(Icons.chevron_right)
            : Badge(
                label: Text('$requests'),
                child: const Icon(Icons.chevron_right),
              ),
        onTap: () => Navigator.pushNamed(context, Routes.friends),
      ),
    );
  }
}
