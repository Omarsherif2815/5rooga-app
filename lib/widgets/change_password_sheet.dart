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

  /// Whether the passwords are shown as text.
  var _show = false;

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
    final md = context.matchDay;
    final newText = _new.text;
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
              Semantics(
                header: true,
                child: Text(
                  'CHANGE PASSWORD',
                  semanticsLabel: 'Change password',
                  style: context.text.headlineMedium,
                ),
              ),
              gap,
              TextFormField(
                controller: _current,
                enabled: !_busy,
                obscureText: !_show,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                validator: (value) => (value ?? '').isEmpty
                    ? 'Enter your current password.'
                    : null,
                decoration: InputDecoration(
                  labelText: 'Current password',
                  suffixIcon: _showButton(),
                ),
              ),
              gap,
              TextFormField(
                controller: _new,
                enabled: !_busy,
                obscureText: !_show,
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                validator: (value) => validateNewPassword(value, _current.text),
                decoration: InputDecoration(
                  labelText: 'New password',
                  suffixIcon: _showButton(),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              _Check(
                'At least 6 characters',
                met: newText.length >= 6,
                color: md.ok,
              ),
              _Check(
                'Different from your current one',
                met: newText.isNotEmpty && newText != _current.text,
                color: md.ok,
              ),
              gap,
              TextFormField(
                controller: _confirm,
                enabled: !_busy,
                obscureText: !_show,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _save(),
                validator: (value) => value != _new.text
                    ? 'Doesn’t match the new password'
                    : null,
                decoration: InputDecoration(
                  labelText: 'Confirm new password',
                  suffixIcon: _showButton(),
                ),
              ),
              if (_error case final error?) ...[
                const SizedBox(height: AppSpacing.md),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style: context.text.bodyMedium?.copyWith(color: md.err),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Text(
                'You’ll stay signed in here. Other devices will be signed out.',
                style: context.text.bodySmall?.copyWith(color: md.muted),
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: _busy ? null : _save,
                child: Text(_busy ? 'Updating…' : 'Update password'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The eye button that shows or hides the passwords.
  Widget _showButton() => IconButton(
    tooltip: _show ? 'Hide password' : 'Show password',
    onPressed: () => setState(() => _show = !_show),
    icon: Icon(
      _show ? Icons.visibility_off_outlined : Icons.visibility_outlined,
    ),
  );
}

/// One rule under the new password: a check when it is met, an empty
/// circle when not (the words say it either way).
class _Check extends StatelessWidget {
  const _Check(this.text, {required this.met, required this.color});

  final String text;
  final bool met;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final shown = met ? color : context.matchDay.muted;
    return Semantics(
      label: '$text: ${met ? 'done' : 'not yet'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Row(
          children: [
            Icon(
              met ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 16,
              color: shown,
            ),
            const SizedBox(width: 6),
            Text(text, style: context.text.bodySmall?.copyWith(color: shown)),
          ],
        ),
      ),
    );
  }
}
