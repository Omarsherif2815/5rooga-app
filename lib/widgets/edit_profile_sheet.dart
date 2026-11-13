import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../providers/auth_provider.dart';
import '../providers/user_provider.dart';
import '../services/auth_api.dart';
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

/// The error shown under the phone field, or null when [value] is empty
/// (it is optional) or 7-15 digits, maybe with a leading "+" and spaces.
String? validatePhone(String? value) {
  final phone = (value ?? '').trim();
  if (phone.isEmpty) return null;
  if (!RegExp(r'^\+?[0-9 ]{7,20}$').hasMatch(phone)) {
    return 'Use digits only, e.g. 010 1234 5678.';
  }
  final digits = phone.replaceAll(RegExp('[^0-9]'), '').length;
  if (digits < 7 || digits > 15) return 'Use 7 to 15 digits.';
  return null;
}

/// The longest bio and dietary note (the same as the database rules).
const maxNoteLength = 80;

/// "Edit profile": opens the Edit profile sheet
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

/// Shows the Edit profile sheet; on save it says "Profile saved.".
///
/// Everyone edits their name, sees their email (read-only) and can ask for
/// a password reset email. Members also have a username (read-only), phone,
/// bio, favourite kinds of places (used by the AI suggestions) and
/// dietary notes. The photo is changed on Profile itself.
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
      ..showSnackBar(const SnackBar(content: Text('Profile saved.')));
  }
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet();

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  final _form = GlobalKey<FormState>();
  late final AppUser _user = context.read<UserProvider>().user;
  late final _name = TextEditingController(text: _user.name);
  late final _phone = TextEditingController(text: _user.phone);
  late final _bio = TextEditingController(text: _user.bio);
  late final _diet = TextEditingController(text: _user.diet);
  late final _favourites = {..._user.favourites};
  String? _error;
  var _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _bio.dispose();
    _diet.dispose();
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
      await context.read<UserProvider>().saveDetails(
        name: _name.text,
        phone: _phone.text,
        bio: _bio.text,
        diet: _diet.text,
        favourites: _favourites,
      );
      if (mounted) Navigator.pop(context, true);
      return;
    } on http.ClientException {
      error = 'No internet connection.';
    } on Exception {
      error = "Couldn't save your profile. Try again.";
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  /// Emails a password reset link (not in demo mode, which has no accounts).
  Future<void> _changePassword() async {
    final auth = context.read<AuthProvider>();
    final messenger = ScaffoldMessenger.of(context);
    String message;
    if (auth.isDemo) {
      message = 'Passwords need an account (not in the demo).';
    } else {
      try {
        await auth.sendPasswordReset(_user.email);
        message = 'We emailed you a link to change your password.';
      } on Exception catch (e) {
        message = e is AuthException ? e.message : "Couldn't send the email.";
      }
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final member = !_user.isManager;
    const gap = SizedBox(height: AppSpacing.lg);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          0,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Edit profile', style: context.text.titleMedium),
              gap,
              TextFormField(
                controller: _name,
                enabled: !_busy,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                validator: validateName,
                decoration: InputDecoration(
                  labelText: 'Your name',
                  helperText:
                      'Shown on your profile and in new outings you organize.',
                  errorText: _error,
                ),
              ),
              gap,
              if (member && _user.username != null) ...[
                _ReadOnly(label: 'Username', value: '@${_user.username}'),
                gap,
              ],
              _ReadOnly(label: 'Email', value: _user.email),
              if (member) ...[
                gap,
                TextFormField(
                  controller: _phone,
                  enabled: !_busy,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  validator: validatePhone,
                  decoration: const InputDecoration(
                    labelText: 'Phone (optional)',
                  ),
                ),
                gap,
                TextFormField(
                  controller: _bio,
                  enabled: !_busy,
                  maxLength: maxNoteLength,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'About you (optional)',
                    hintText: 'Padel every Friday',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text('Favourite places', style: context.text.titleSmall),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Helps the AI suggest places you like.',
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final kind in VenueKind.values)
                      FilterChip(
                        label: Text(kind.label),
                        selected: _favourites.contains(kind.name),
                        onSelected: _busy
                            ? null
                            : (on) => setState(
                                () => on
                                    ? _favourites.add(kind.name)
                                    : _favourites.remove(kind.name),
                              ),
                      ),
                  ],
                ),
                gap,
                TextFormField(
                  controller: _diet,
                  enabled: !_busy,
                  maxLength: maxNoteLength,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Dietary notes (optional)',
                    hintText: 'Vegetarian, no pork',
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: _busy ? null : _changePassword,
                  icon: const Icon(Icons.lock_reset_outlined),
                  label: const Text('Change password'),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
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
      ),
    );
  }
}

/// A field the user can see but not change (username, email).
class _ReadOnly extends StatelessWidget {
  const _ReadOnly({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: context.text.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(value, style: context.text.bodyLarge),
      ],
    );
  }
}
