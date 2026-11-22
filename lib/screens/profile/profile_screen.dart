import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../logic/points.dart';
import '../../providers/outings_provider.dart';
import '../../providers/theme_mode_provider.dart';
import '../../providers/user_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/change_password_sheet.dart';
import '../../widgets/edit_profile_sheet.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/profile_photo_button.dart';
import '../../widgets/scoreboard_panel.dart';
import '../../widgets/state_message.dart';
import '../../widgets/user_load_error.dart';

export '../../widgets/profile_photo_button.dart'
    show PhotoPicker, pickWithImagePicker;

/// The app version shown under About (keep it the same as `version:` in
/// pubspec.yaml).
const appVersion = '1.0.0';

/// Side padding of the redesigned screens.
const _edge = 20.0;

/// Profile (screen 20, the "player card"): a scoreboard with the photo,
/// name, @username and the outings / friends / points numbers, then the
/// Edit profile, Change password, Friends and Rewards rows, the Theme
/// choice, About and Sign out.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.pickPhoto = pickWithImagePicker});

  /// How a photo is picked; tests pass a fake.
  final PhotoPicker pickPhoto;

  @override
  Widget build(BuildContext context) {
    final userProvider = context.watch<UserProvider>();
    final user = userProvider.user;
    final themeMode = context.watch<ThemeModeProvider?>();
    const gap = SizedBox(height: AppSpacing.md);

    // 100 points = 10 EGP off: what the balance can take off a bill now.
    final off = PointsRules.discountFor(userProvider.points);

    return Scaffold(
      // Live, the first load: a spinner, not a blank name and 0 points.
      body: userProvider.loading && user.name.isEmpty
          ? const LoadingMessage('Loading your profile')
          : SafeArea(
              bottom: false,
              child: ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  _edge,
                  _edge,
                  _edge,
                  AppSpacing.xl,
                ),
                children: [
                  const UserLoadError(),
                  _PlayerCard(pickPhoto: pickPhoto),
                  gap,
                  _Group(
                    children: [
                      _Row(
                        icon: Icons.edit_outlined,
                        title: 'Edit profile',
                        onTap: () => showEditProfileSheet(context),
                      ),
                      _Row(
                        icon: Icons.key_outlined,
                        title: 'Change password',
                        onTap: () => showChangePasswordSheet(context),
                      ),
                      if (!user.isManager) const FriendsRow(),
                      _Row(
                        icon: Icons.military_tech_outlined,
                        title: off.isPositive
                            ? 'Rewards · ${off.format()} off ready'
                            : 'Rewards',
                        onTap: () =>
                            Navigator.pushNamed(context, Routes.rewards),
                      ),
                    ],
                  ),
                  if (themeMode != null) ...[
                    gap,
                    _ThemeCard(provider: themeMode),
                  ],
                  gap,
                  _Group(
                    children: [
                      _Row(
                        icon: Icons.info_outline,
                        title: 'About',
                        chevron: false,
                        trailing: Text(
                          'v$appVersion',
                          style: context.amountStyle(
                            15,
                            color: context.matchDay.muted,
                            weight: FontWeight.w500,
                          ),
                        ),
                      ),
                      _Row(
                        icon: Icons.logout,
                        title: 'Sign out',
                        color: context.matchDay.err,
                        chevron: false,
                        onTap: () => signOutAndLeave(context),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }
}

/// The scoreboard at the top: "Player since", @username, the photo with an
/// amber ring, the name in big capitals, and three numbers.
class _PlayerCard extends StatelessWidget {
  const _PlayerCard({required this.pickPhoto});

  final PhotoPicker pickPhoto;

  @override
  Widget build(BuildContext context) {
    final users = context.watch<UserProvider>();
    final outings = context.watch<OutingsProvider?>();
    final user = users.user;
    final md = context.matchDay;
    final since = user.createdAt;
    final username = user.username;
    final outingCount =
        (outings?.upcoming.length ?? 0) + (outings?.past.length ?? 0);

    return ScoreboardPanel(
      label: since == null
          ? 'Player'
          : 'Player since ${DateFormat('MMM y').format(since)}',
      value: username == null ? null : '@$username',
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: md.amber,
                  shape: BoxShape.circle,
                ),
                child: PersonAvatar(
                  name: user.name,
                  colorIndex: 0,
                  size: 84,
                  photoUrl: user.photoUrl,
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.name.toUpperCase(),
                      semanticsLabel: user.name,
                      style: context
                          .amountStyle(36, color: md.onScoreboard)
                          .copyWith(height: 1),
                    ),
                    ProfilePhotoButton(pickPhoto: pickPhoto, color: md.amber),
                  ],
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            _Stat(label: 'Outings', value: '$outingCount'),
            _Stat(label: 'Friends', value: '${users.friends.length}'),
            _Stat(label: 'Points', value: '${users.points}', amber: true),
          ],
        ),
      ],
    );
  }
}

/// One of the three numbers under the name, e.g. "POINTS 240".
class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.amber = false});

  final String label;
  final String value;
  final bool amber;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return Expanded(
      child: MergeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            border: BorderDirectional(
              start: BorderSide(color: md.onScoreboard.withValues(alpha: .1)),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                semanticsLabel: label,
                style: context.overline(color: md.scoreboardMuted),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: context
                    .amountStyle(26, color: amber ? md.amber : md.onScoreboard)
                    .copyWith(height: 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A card of rows split by thin lines (the design's "group").
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(indent: 16, endIndent: 16),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// One row of a [_Group]: a green icon, the title, then [trailing] and a
/// chevron when it opens something.
class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    this.onTap,
    this.trailing,
    this.color,
    this.chevron = true,
  });

  final IconData icon;
  final String title;
  final VoidCallback? onTap;
  final Widget? trailing;

  /// Icon and text colour instead of the default (red for Sign out).
  final Color? color;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    return ListTile(
      minTileHeight: AppSizes.minTouchTarget,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      iconColor: color ?? context.colors.primary,
      textColor: color,
      leading: Icon(icon),
      title: Text(title),
      trailing: trailing == null && !chevron
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ?trailing,
                if (chevron) ...[
                  if (trailing != null) const SizedBox(width: AppSpacing.xs),
                  Icon(Icons.chevron_right, color: context.matchDay.muted),
                ],
              ],
            ),
      onTap: onTap,
    );
  }
}

/// Theme: Light / Dark / System, remembered on the phone.
class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.provider});

  final ThemeModeProvider provider;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Theme',
              style: context.text.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                minimumSize: const Size(0, AppSizes.minTouchTarget),
                backgroundColor: md.fill,
                foregroundColor: context.colors.onSurface,
                selectedBackgroundColor: md.scoreboard,
                selectedForegroundColor: md.amber,
                side: BorderSide(color: md.fill),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: context
                    .amountStyle(14, weight: FontWeight.w600)
                    .copyWith(letterSpacing: 14 * .06),
              ),
              segments: const [
                ButtonSegment(
                  value: ThemeMode.light,
                  icon: Icon(Icons.light_mode_outlined, size: 20),
                  label: Text('LIGHT', semanticsLabel: 'Light'),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  icon: Icon(Icons.dark_mode_outlined, size: 20),
                  label: Text('DARK', semanticsLabel: 'Dark'),
                ),
                ButtonSegment(
                  value: ThemeMode.system,
                  label: Text('SYSTEM', semanticsLabel: 'System'),
                ),
              ],
              selected: {provider.mode},
              onSelectionChanged: (modes) => provider.setMode(modes.single),
            ),
          ],
        ),
      ),
    );
  }
}

/// The "Friends" row: opens Friends, with an amber "2 requests" chip when
/// friend requests are waiting.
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
    final requests = context.watch<UserProvider>().requests.length;
    final label = requests == 1 ? '1 request' : '$requests requests';
    return _Row(
      icon: Icons.groups_outlined,
      title: 'Friends',
      trailing: requests == 0
          ? null
          : Container(
              height: 26,
              padding: const EdgeInsets.symmetric(horizontal: 9),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.matchDay.amber,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                label.toUpperCase(),
                semanticsLabel: label,
                style: context
                    .amountStyle(
                      13,
                      color: MatchDayColors.ink,
                      weight: FontWeight.w600,
                    )
                    .copyWith(letterSpacing: 13 * .06),
              ),
            ),
      onTap: () => Navigator.pushNamed(context, Routes.friends),
    );
  }
}
