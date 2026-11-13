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

/// Friends (opened from Profile, change #11): the friend requests waiting
/// (Accept / Decline), "Add a friend", the friends (each with a menu to
/// Remove or Block) and the people you blocked (Unblock).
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
    return Scaffold(
      appBar: AppBar(title: const Text('Friends')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          if (users.requests.isNotEmpty) ...[
            _Overline('Requests'),
            for (final request in users.requests)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: PersonAvatar(
                          name: request.name,
                          colorIndex: 1,
                        ),
                        title: Text(
                          '${request.name} sent you a friend request',
                        ),
                        subtitle: Text('@${request.username}'),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: idle
                                  ? () => _run(
                                      request.uid,
                                      () => users.decline(request),
                                      'Request declined.',
                                    )
                                  : null,
                              child: const Text('Decline'),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: FilledButton(
                              onPressed: idle
                                  ? () => _run(
                                      request.uid,
                                      () => users.accept(request),
                                      '${request.name} is now your friend.',
                                    )
                                  : null,
                              child: const Text('Accept'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.lg),
          ],
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(AppSizes.minTouchTarget),
            ),
            onPressed: () => showAddFriendDialog(context),
            icon: const Icon(Icons.person_add_alt_1_outlined),
            label: const Text('Add a friend'),
          ),
          const SizedBox(height: AppSpacing.lg),
          _Overline(switch (users.friends.length) {
            1 => '1 friend',
            final n => '$n friends',
          }),
          if (users.friends.isEmpty)
            Text(
              "You haven't added any friends yet.",
              style: context.text.bodyMedium,
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final friend in users.friends)
                    ListTile(
                      leading: PersonAvatar(
                        name: friend.name,
                        colorIndex: friend.colorIndex,
                      ),
                      title: Text(friend.name),
                      trailing: PopupMenuButton<bool>(
                        tooltip: 'Options for ${friend.name}',
                        enabled: idle,
                        onSelected: (block) => _remove(friend, block: block),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: false,
                            child: Text('Remove friend'),
                          ),
                          PopupMenuItem(value: true, child: Text('Block')),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          if (users.blocked.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            _Overline('Blocked'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final person in users.blocked)
                    ListTile(
                      leading: const Icon(Icons.block),
                      title: Text(person.name),
                      subtitle: person.username.isEmpty
                          ? null
                          : Text('@${person.username}'),
                      trailing: TextButton(
                        onPressed: idle ? () => _unblock(person) : null,
                        child: const Text('Unblock'),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A section title such as "REQUESTS".
class _Overline extends StatelessWidget {
  const _Overline(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Text(text.toUpperCase(), style: context.text.labelSmall),
  );
}
