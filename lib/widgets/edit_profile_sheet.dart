import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../providers/user_provider.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';

/// The error shown under the name field, or null when [value] is a good
/// display name: required, 2 to 40 characters after trimming.
String? validateName(String? value) {
  final name = (value ?? '').trim();
  if (name.isEmpty) return 'Enter your name.';
  if (name.length < 2) return 'Your name needs at least 2 characters.';
  if (name.length > 40) return 'Your name can have at most 40 characters.';
  return null;
}

/// "Edit profile": opens a sheet to change the display name
/// (members on Profile, managers on Venue settings).
class EditProfileButton extends StatelessWidget {
  const EditProfileButton({super.key});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      ),
      onPressed: () => showEditProfileSheet(context),
      icon: const Icon(Icons.edit_outlined),
      label: const Text('Edit profile'),
    );
  }
}

/// Shows the Edit profile sheet; on save it says "Name saved.".
Future<void> showEditProfileSheet(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => const _EditProfileSheet(),
  );
  if (saved == true) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Name saved.')));
  }
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet();

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: context.read<UserProvider>().user.name,
  );
  String? _error;
  var _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await context.read<UserProvider>().setName(_name.text);
      if (mounted) Navigator.pop(context, true);
      return;
    } on http.ClientException {
      error = 'No internet connection.';
    } on Exception {
      error = "Couldn't save your name. Try again.";
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screen,
        0,
        AppSpacing.screen,
        AppSpacing.xl + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Edit profile', style: context.text.titleMedium),
            const SizedBox(height: AppSpacing.lg),
            TextFormField(
              controller: _name,
              autofocus: true,
              enabled: !_busy,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _save(),
              validator: validateName,
              decoration: InputDecoration(
                labelText: 'Your name',
                helperText:
                    'Shown on your profile and in new outings you organize.',
                errorText: _error,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Saving…' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }
}
