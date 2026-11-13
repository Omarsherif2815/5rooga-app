import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/user_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/edit_profile_sheet.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/profile_photo_button.dart';
import '../../widgets/state_message.dart';
import '../../widgets/user_load_error.dart';
import '../home/points_card.dart';

export '../../widgets/profile_photo_button.dart'
    show PhotoPicker, pickWithImagePicker;

/// Profile: who you are, a Friends row (opens Friends), your points,
/// and Sign out.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.pickPhoto = pickWithImagePicker});

  /// How a photo is picked; tests pass a fake.
  final PhotoPicker pickPhoto;

  @override
  Widget build(BuildContext context) {
    final userProvider = context.watch<UserProvider>();
    final user = userProvider.user;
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
                          if (user.username case final username?)
                            Text('@$username', style: context.text.bodySmall),
                          ProfilePhotoButton(pickPhoto: pickPhoto),
                        ],
                      ),
                    ),
                  ],
                ),
                if (!user.isManager) ...[
                  const SizedBox(height: AppSpacing.xl),
                  const FriendsRow(),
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
