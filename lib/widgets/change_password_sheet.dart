import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/auth_api.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';

/// The error shown under the new password, or null when it is fine:
/// at least 6 characters (Firebase's minimum) and not the current one.
String? validateNewPassword(String? value, String current) {
  final password = value ?? '';
  if (password.isEmpty) return 'Enter a new password.';
  if (password.length < 6) return 'Use at least 6 characters.';
  if (password == current) return 'Pick a password different from the old one.';
  return null;
}

/// Shows the Change password sheet; on success it says "Password changed.".
///
/// The demo has no accounts, so there it only says so.
Future<void> showChangePasswordSheet(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  if (context.read<AuthProvider?>()?.isDemo ?? true) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Passwords need an account (not in the demo).'),
        ),
      );
    return;
  }
  final changed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => const _ChangePasswordSheet(),
  );
  if (changed == true) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Password changed.')));
  }
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet();

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;
  var _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String error;
    try {
      await context.read<AuthProvider>().changePassword(
        current: _current.text,
        newPassword: _new.text,
      );
      if (mounted) Navigator.pop(context, true);
      return;
    } on AuthException catch (e) {
      error = e.message;
    } on Exception {
      error = "Couldn't change your password. Try again.";
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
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
              Text('Change password', style: context.text.titleMedium),
              gap,
              TextFormField(
                controller: _current,
                enabled: !_busy,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.next,
                validator: (value) => (value ?? '').isEmpty
                    ? 'Enter your current password.'
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Current password',
                ),
              ),
              gap,
              TextFormField(
                controller: _new,
                enabled: !_busy,
                obscureText: true,
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.next,
                validator: (value) => validateNewPassword(value, _current.text),
                decoration: const InputDecoration(
                  labelText: 'New password',
                  helperText: 'At least 6 characters.',
                ),
              ),
              gap,
              TextFormField(
                controller: _confirm,
                enabled: !_busy,
                obscureText: true,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _save(),
                validator: (value) => value != _new.text
                    ? "The two new passwords don't match."
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Confirm new password',
                ),
              ),
              if (_error case final error?) ...[
                const SizedBox(height: AppSpacing.md),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style: context.text.bodyMedium?.copyWith(
                      color: context.colors.error,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: _busy ? null : _save,
                child: Text(_busy ? 'Changing…' : 'Change password'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
