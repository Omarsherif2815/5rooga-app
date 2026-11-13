import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../providers/user_provider.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';

/// Asks for a friend's code and adds them ([UserProvider.addFriend]).
///
/// Errors ("No one has that code", "That's your own code", no connection)
/// show under the field and the dialog stays open. On success it closes,
/// says "Sara is now in your friends." and returns the friend; null when
/// cancelled. Used on Profile, New outing and the Edit outing sheet.
Future<Member?> showAddFriendDialog(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final friend = await showDialog<Member>(
    context: context,
    builder: (context) => const _AddFriendDialog(),
  );
  if (friend != null) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('${friend.name} is now in your friends.')),
      );
  }
  return friend;
}

class _AddFriendDialog extends StatefulWidget {
  const _AddFriendDialog();

  @override
  State<_AddFriendDialog> createState() => _AddFriendDialogState();
}

class _AddFriendDialogState extends State<_AddFriendDialog> {
  final _code = TextEditingController();
  String? _error;
  var _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      final friend = await context.read<UserProvider>().addFriend(_code.text);
      if (mounted) Navigator.pop(context, friend);
      return;
    } on FriendCodeException catch (e) {
      error = e.message;
    } on http.ClientException {
      error = 'No internet connection.';
    } on Exception {
      error = "Couldn't add your friend. Try again.";
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add a friend'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Ask your friend for the code on their Profile.',
            style: context.text.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          TextField(
            controller: _code,
            autofocus: true,
            enabled: !_busy,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _add(),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: InputDecoration(
              labelText: 'Friend code',
              hintText: 'e.g. H4TR9B',
              errorText: _error,
              errorMaxLines: 2,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _add,
          child: _busy
              ? Semantics(
                  label: 'Adding',
                  child: const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : const Text('Add'),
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
