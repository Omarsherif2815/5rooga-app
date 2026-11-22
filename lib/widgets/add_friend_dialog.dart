import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../providers/user_provider.dart';
import '../services/backend_api.dart';
import '../services/users_api.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import 'person_avatar.dart';

/// Finds people by part of their username or name and sends them a friend
/// request ([UserProvider.searchPeople], [UserProvider.sendRequest]).
///
/// It searches as you type (after a short pause) and lists the matches with
/// their name, @username and photo. Each has the button that fits: Send
/// request, Cancel request (already sent), or none (it's you, already
/// friends, or they asked you). Errors show under the field and the dialog
/// stays open. Used on Profile, Friends, New outing and the Edit outing sheet.
Future<void> showAddFriendDialog(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => const _AddFriendDialog(),
);

typedef _Match = ({FoundUser user, FriendStatus status});

class _AddFriendDialog extends StatefulWidget {
  const _AddFriendDialog();

  @override
  State<_AddFriendDialog> createState() => _AddFriendDialogState();
}

class _AddFriendDialogState extends State<_AddFriendDialog> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<_Match>? _matches;
  String? _error;
  var _busy = false;

  /// Which search is the latest, so an older, slower answer is ignored.
  var _searchId = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  /// Runs [action]; a failure shows under the field.
  Future<void> _run(Future<void> Function(UserProvider users) action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await action(context.read<UserProvider>());
    } on FriendException catch (e) {
      error = e.message;
    } on BackendException catch (e) {
      // The server's own message, e.g. "You're already friends."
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

  void _onChanged(String text) {
    _debounce?.cancel();
    if (UsersApi.cleanUsername(text).length < 2) {
      setState(() {
        _matches = null;
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), _search);
  }

  Future<void> _search() {
    _debounce?.cancel();
    final id = ++_searchId;
    return _run((users) async {
      final matches = await users.searchPeople(_query.text);
      if (id == _searchId) _matches = matches;
    });
  }

  /// Shows [user] with [status] in the list (after a request is sent or
  /// cancelled).
  void _setStatus(FoundUser user, FriendStatus status) {
    _matches = [
      for (final m in _matches ?? const <_Match>[])
        m.user.uid == user.uid ? (user: user, status: status) : m,
    ];
  }

  Future<void> _send(FoundUser user) => _run((users) async {
    await users.sendRequest(user.uid);
    _setStatus(user, FriendStatus.requested);
  });

  Future<void> _cancel(FoundUser user) => _run((users) async {
    await users.cancelRequest(user.uid);
    _setStatus(user, FriendStatus.none);
  });

  @override
  Widget build(BuildContext context) {
    final matches = _matches;
    return AlertDialog(
      title: Text(
        'ADD A FRIEND',
        semanticsLabel: 'Add a friend',
        style: context.text.headlineSmall,
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Search by name or username. They get a friend request, and '
              'once they accept you can invite each other to outings.',
              style: context.text.bodyMedium?.copyWith(
                color: context.matchDay.muted,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _query,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.search,
              onChanged: _onChanged,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                labelText: 'Name or username',
                prefixIcon: const Icon(Icons.person_search_outlined),
                errorText: _error,
                errorMaxLines: 2,
                suffixIcon: _busy
                    ? const Padding(
                        padding: EdgeInsets.all(AppSpacing.md),
                        child: SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : IconButton(
                        tooltip: 'Find',
                        onPressed: _search,
                        icon: const Icon(Icons.search),
                      ),
              ),
            ),
            if (matches != null && matches.isEmpty && _error == null) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                'No one matches that.',
                style: context.text.bodyMedium?.copyWith(
                  color: context.matchDay.muted,
                ),
              ),
            ],
            if (matches != null && matches.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final m in matches)
                      _MatchTile(
                        match: m,
                        busy: _busy,
                        onSend: () => _send(m.user),
                        onCancel: () => _cancel(m.user),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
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

/// One person in the results: photo, name, how they stand with the user
/// (or their @username), and the button that fits.
class _MatchTile extends StatelessWidget {
  const _MatchTile({
    required this.match,
    required this.busy,
    required this.onSend,
    required this.onCancel,
  });

  final _Match match;
  final bool busy;
  final VoidCallback onSend;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final user = match.user;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: PersonAvatar(
        name: user.name,
        colorIndex: 1,
        photoUrl: user.photoUrl,
      ),
      title: Text(user.name),
      subtitle: Text(switch (match.status) {
        FriendStatus.you => "That's you",
        FriendStatus.friend => 'Already your friend',
        FriendStatus.requested => 'Request sent',
        FriendStatus.askedYou => 'Sent you a request. Accept it on Friends.',
        FriendStatus.none => '@${user.username}',
      }),
      trailing: switch (match.status) {
        FriendStatus.none => FilledButton.tonal(
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            textStyle: context.text.labelLarge?.copyWith(fontSize: 15),
          ),
          onPressed: busy ? null : onSend,
          child: const Text('Add'),
        ),
        FriendStatus.requested => TextButton(
          onPressed: busy ? null : onCancel,
          child: const Text('Cancel'),
        ),
        _ => null,
      },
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
