import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/user_provider.dart';
import '../../services/backend_api.dart';
import '../../services/users_api.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/add_friend_dialog.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/scoreboard_panel.dart';

/// Friends, "Your squad" (screen 22, opened from Profile): "Add a friend",
/// the friend requests waiting on a scoreboard (Accept / Decline), the
/// friends (each with a menu to Remove or Block) and the people you
/// blocked (Unblock).
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  /// The person an action is running for, so the buttons are off meanwhile.
  String? _busyUid;

  @override
  void initState() {
    super.initState();
    // Requests or friends may have changed since sign-in.
    context.read<UserProvider>().refreshFriends();
  }

  /// Runs [action] for [uid] and shows [done] (or why it failed).
  Future<void> _run(
    String uid,
    Future<void> Function() action,
    String done,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyUid = uid);
    String text;
    try {
      await action();
      text = done;
    } on FriendException catch (e) {
      text = e.message;
    } on BackendException catch (e) {
      // The server's own message, e.g. "You're already friends."
      text = e.message;
    } on http.ClientException {
      text = 'No internet connection.';
    } on Exception {
      text = 'Something went wrong. Try again.';
    }
    if (mounted) setState(() => _busyUid = null);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Asks first, then removes (or blocks) [friend].
  Future<void> _remove(Member friend, {required bool block}) async {
    final users = context.read<UserProvider>();
    final ok = await showConfirmSheet(
      context,
      title: block ? 'Block ${friend.name}?' : 'Remove ${friend.name}?',
      lines: const [],
      note: block
          ? "You won't be friends any more. They can't find you, send you "
                "requests or invite you to outings. You can unblock them later."
          : "You won't be friends any more, for both of you.",
      confirmLabel: block ? 'Block' : 'Remove friend',
    );
    if (!ok || !mounted) return;
    await _run(
      friend.id,
      () => users.removeFriend(friend, block: block),
      block ? '${friend.name} is blocked.' : '${friend.name} was removed.',
    );
  }

  Future<void> _unblock(BlockedUser person) async {
    final users = context.read<UserProvider>();
    final ok = await showConfirmSheet(
      context,
      title: 'Unblock ${person.name}?',
      lines: const [],
      note: 'They can find you and send you a friend request again.',
      confirmLabel: 'Unblock',
    );
    if (!ok || !mounted) return;
    await _run(
      person.uid,
      () => users.unblock(person),
      '${person.name} is unblocked.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final users = context.watch<UserProvider>();
    final idle = _busyUid == null;
    final md = context.matchDay;
    final requests = users.requests;
    const gap = SizedBox(height: AppSpacing.md);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'YOUR SQUAD',
          semanticsLabel: 'Your squad',
          style: context.text.headlineMedium,
        ),
      ),
      body: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(
          20,
          AppSpacing.xs,
          20,
          AppSpacing.xl,
        ),
        children: [
          _AddFriendField(onTap: () => showAddFriendDialog(context)),
          if (requests.isNotEmpty) ...[
            gap,
            ScoreboardPanel(
              label: 'Friend requests',
              value: '${requests.length} new',
              children: [
                for (final request in requests)
                  _RequestRow(
                    request: request,
                    onDecline: idle
                        ? () => _run(
                            request.uid,
                            () => users.decline(request),
                            'Request declined.',
                          )
                        : null,
                    onAccept: idle
                        ? () => _run(
                            request.uid,
                            () => users.accept(request),
                            '${request.name} is now your friend.',
                          )
                        : null,
                  ),
              ],
            ),
          ],
          gap,
          _Overline('Squad · ${users.friends.length}'),
          if (users.friends.isEmpty)
            Text(
              "You haven't added any friends yet.",
              style: context.text.bodyMedium?.copyWith(color: md.muted),
            )
          else
            _Group(
              children: [
                for (final friend in users.friends)
                  _PersonRow(
                    avatar: PersonAvatar(
                      name: friend.name,
                      colorIndex: friend.colorIndex,
                      size: 30,
                    ),
                    name: friend.name,
                    trailing: PopupMenuButton<bool>(
                      tooltip: 'More for ${friend.name}: remove or block',
                      icon: const Icon(Icons.more_vert),
                      enabled: idle,
                      onSelected: (block) => _remove(friend, block: block),
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: false,
                          child: Row(
                            children: [
                              Icon(Icons.person_remove_outlined, size: 20),
                              SizedBox(width: AppSpacing.md),
                              Text('Remove friend'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: true,
                          child: Row(
                            children: [
                              Icon(Icons.block, size: 20, color: md.err),
                              const SizedBox(width: AppSpacing.md),
                              Text(
                                'Block ${friend.name}',
                                style: TextStyle(color: md.err),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          if (users.blocked.isNotEmpty) ...[
            gap,
            _Overline('Blocked'),
            _Group(
              children: [
                for (final person in users.blocked)
                  _PersonRow(
                    avatar: Icon(Icons.block, color: md.muted),
                    name: person.name,
                    username: person.username.isEmpty
                        ? null
                        : '@${person.username}',
                    trailing: TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: idle ? () => _unblock(person) : null,
                      child: const Text('Unblock'),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A friend request on the scoreboard: who, @username, Decline (×) and an
/// amber Accept.
class _RequestRow extends StatelessWidget {
  const _RequestRow({
    required this.request,
    required this.onDecline,
    required this.onAccept,
  });

  final FriendRequest request;
  final VoidCallback? onDecline;
  final VoidCallback? onAccept;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          PersonAvatar(name: request.name, colorIndex: 1, size: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.name.toUpperCase(),
                  semanticsLabel: '${request.name} sent you a friend request',
                  style: context
                      .amountStyle(18, color: md.onScoreboard)
                      .copyWith(height: 1.05),
                ),
                Text(
                  '@${request.username}',
                  style: context.text.bodySmall?.copyWith(
                    color: md.scoreboardMuted,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Decline ${request.name}',
            style: IconButton.styleFrom(
              backgroundColor: md.onScoreboard.withValues(alpha: .1),
              foregroundColor: md.onScoreboard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              minimumSize: const Size.square(48),
            ),
            onPressed: onDecline,
            icon: const Icon(Icons.close),
          ),
          const SizedBox(width: AppSpacing.sm),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: md.amber,
              foregroundColor: MatchDayColors.ink,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              textStyle: context.text.labelLarge?.copyWith(fontSize: 15),
            ),
            onPressed: onAccept,
            child: const Text('Accept'),
          ),
        ],
      ),
    );
  }
}

/// Looks like the design's search field; opens the Add a friend dialog,
/// which searches by name or username.
class _AddFriendField extends StatelessWidget {
  const _AddFriendField({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = context.matchDay.muted;
    return Material(
      color: context.colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: context.colors.outline, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 14),
            child: Row(
              children: [
                Icon(Icons.person_search_outlined, color: muted),
                const SizedBox(width: AppSpacing.sm),
                const Expanded(child: Text('Add a friend')),
                Text(
                  'Name or username',
                  style: context.text.bodyMedium?.copyWith(color: muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A card of people rows split by thin lines.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// One person: avatar, name (and @username), then [trailing].
class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.avatar,
    required this.name,
    required this.trailing,
    this.username,
  });

  final Widget avatar;
  final String name;
  final String? username;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final username = this.username;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Row(
        children: [
          avatar,
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(name, style: context.text.bodyLarge),
                if (username != null)
                  Text(
                    username,
                    style: context.amountStyle(
                      12,
                      color: context.matchDay.muted,
                      weight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}

/// A section title such as "SQUAD · 4".
class _Overline extends StatelessWidget {
  const _Overline(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.sm),
    child: Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        semanticsLabel: text,
        style: context.overline(),
      ),
    ),
  );
}
