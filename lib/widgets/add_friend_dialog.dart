import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../providers/user_provider.dart';
import '../services/users_api.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import 'person_avatar.dart';

/// Finds someone by their exact username and sends them a friend request
/// ([UserProvider.findPerson], [UserProvider.sendRequest]).
///
/// The match shows with their name and photo, and one button that fits:
/// Send request, Cancel request (already sent), or nothing (it's you, or
/// you're already friends). Errors show under the field and the dialog
/// stays open. Used on Profile, New outing and the Edit outing sheet.
Future<void> showAddFriendDialog(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => const _AddFriendDialog(),
);

class _AddFriendDialog extends StatefulWidget {
  const _AddFriendDialog();

  @override
  State<_AddFriendDialog> createState() => _AddFriendDialogState();
}

class _AddFriendDialogState extends State<_AddFriendDialog> {
  final _username = TextEditingController();
  ({FoundUser user, FriendStatus status})? _match;
  String? _error;
  var _busy = false;

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  /// Runs [action]; a failure shows under the field.
  Future<void> _run(Future<void> Function(UserProvider users) action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await action(context.read<UserProvider>());
    } on FriendException catch (e) {
      error = e.message;
    } on http.ClientException {
      error = 'No internet connection.';
    } on Exception {
      error = 'Something went wrong. Try again.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  Future<void> _find() => _run((users) async {
    _match = null;
    final match = await users.findPerson(_username.text);
    if (match == null) throw const FriendException('No one has that username.');
    _match = match;
  });

  Future<void> _send(FoundUser user) => _run((users) async {
    await users.sendRequest(user.uid);
    _match = (user: user, status: FriendStatus.requested);
  });

  Future<void> _cancel(FoundUser user) => _run((users) async {
    await users.cancelRequest(user.uid);
    _match = (user: user, status: FriendStatus.none);
  });

  @override
  Widget build(BuildContext context) {
    final match = _match;
    return AlertDialog(
      title: const Text('Add a friend'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Type your friend\'s username. They get a friend request, and '
            'once they accept you can invite each other to outings.',
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          TextField(
            controller: _username,
            autofocus: true,
            enabled: !_busy,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _find(),
            onChanged: (_) {
              if (_error != null || _match != null) {
                setState(() {
                  _error = null;
                  _match = null;
                });
              }
            },
            decoration: InputDecoration(
              labelText: 'Username',
              prefixText: '@',
              errorText: _error,
              errorMaxLines: 2,
              suffixIcon: IconButton(
                tooltip: 'Find',
                onPressed: _busy ? null : _find,
                icon: const Icon(Icons.search),
              ),
            ),
          ),
          if (match != null) ...[
            const SizedBox(height: AppSpacing.md),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: PersonAvatar(
                name: match.user.name,
                colorIndex: 1,
                photoUrl: match.user.photoUrl,
              ),
              title: Text(match.user.name),
              subtitle: Text(switch (match.status) {
                FriendStatus.you => "That's you",
                FriendStatus.friend => 'Already your friend',
                FriendStatus.requested => 'Request sent',
                FriendStatus.askedYou =>
                  'Sent you a request. Accept it on Friends.',
                FriendStatus.none =>
                  '@${UsersApi.cleanUsername(_username.text)}',
              }),
            ),
            if (match.status == FriendStatus.none)
              FilledButton(
                onPressed: _busy ? null : () => _send(match.user),
                child: const Text('Send request'),
              ),
            if (match.status == FriendStatus.requested)
              OutlinedButton(
                onPressed: _busy ? null : () => _cancel(match.user),
                child: const Text('Cancel request'),
              ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

/// "Add a friend" as a text link, for pickers with no one (left) to pick.
class AddFriendLink extends StatelessWidget {
  const AddFriendLink({super.key});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, AppSizes.minTouchTarget),
        ),
        onPressed: () => showAddFriendDialog(context),
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Add a friend'),
      ),
    );
  }
}
