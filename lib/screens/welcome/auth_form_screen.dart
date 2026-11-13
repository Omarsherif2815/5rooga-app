import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../router.dart';
import '../../services/auth_api.dart';
import '../../services/users_api.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';

/// The first page: sign in, or create an account, with email and password.
///
/// Only members create an account here. Venue managers sign in with the
/// account the admin made for them (README); the app reads the role from
/// `users/{uid}` and opens the right home ([homeRouteFor]).
///
/// Creating an account asks for a unique username (3-20 lowercase letters,
/// numbers and `_`), checked as you type ("Available" / "Taken").
/// Errors show above the button; "Forgot password?" asks Firebase to email
/// a reset link ([AuthProvider.sendPasswordReset]).
///
/// When the account exists but its profile could not be saved (e.g. the
/// phone went offline after sign-up), or it was made before usernames, the
/// same screen asks for what is missing ([AuthProvider.needsProfile]). The route guards open it for
/// every page while that is so (also after a restart), and the step can
/// only be left by saving or signing out.
///
/// In demo mode (no Firebase set up) there is nothing to sign in to, so it
/// shows two buttons instead: try the demo as Youssef or as Café Nile.
class AuthFormScreen extends StatefulWidget {
  const AuthFormScreen({super.key});

  /// Shortest password Firebase accepts.
  static const minPassword = 6;

  /// Longest name.
  static const maxName = 40;

  @override
  State<AuthFormScreen> createState() => _AuthFormScreenState();
}

enum _Mode { signIn, createAccount }

class _AuthFormScreenState extends State<AuthFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  _Mode _mode = _Mode.signIn;
  bool _started = false;

  /// True when only the profile (name and/or username) is still missing.
  bool _profileStep = false;

  /// What the username check found: "Available", "Taken", or null while
  /// it hasn't answered (or the text isn't a username).
  String? _usernameNote;
  bool _usernameTaken = false;
  Timer? _usernameTimer;
  bool _busy = false;
  bool _hidePassword = true;

  /// An email error from Firebase (`INVALID_EMAIL`), shown under the field.
  String? _emailError;

  /// Any other error (wrong password, no internet...), shown above the
  /// button.
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Opened by the route guards for an account without a profile.
    final auth = context.read<AuthProvider?>();
    if (auth != null && auth.isSignedIn && auth.needsProfile) {
      _profileStep = true;
    }
  }

  @override
  void dispose() {
    _usernameTimer?.cancel();
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  bool get _asksName => _profileStep
      ? context.read<AuthProvider>().needsName
      : _mode == _Mode.createAccount;

  bool get _asksUsername => _profileStep || _mode == _Mode.createAccount;

  String? _validateUsername(String? value) {
    final error = UsersApi.usernameError(UsersApi.cleanUsername(value ?? ''));
    if (error != null) return error;
    return _usernameTaken ? 'That username is taken.' : null;
  }

  /// Checks the username 400 ms after the last key (live mode only).
  void _onUsernameChanged(String text) {
    _usernameTimer?.cancel();
    final username = UsersApi.cleanUsername(text);
    setState(() {
      _usernameNote = null;
      _usernameTaken = false;
    });
    final users = context.read<AuthProvider>().services.users;
    if (users == null || UsersApi.usernameError(username) != null) return;
    _usernameTimer = Timer(const Duration(milliseconds: 400), () async {
      try {
        final owner = await users.uidOf(username);
        if (!mounted || UsersApi.cleanUsername(_username.text) != username) {
          return;
        }
        final mine = owner == context.read<AuthProvider>().session?.uid;
        setState(() {
          _usernameTaken = owner != null && !mine;
          _usernameNote = _usernameTaken ? null : 'Available';
        });
      } on Exception {
        // Offline: the check runs again when the account is created.
      }
    });
  }

  String? _validateName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'Enter your name.';
    if (name.length > AuthFormScreen.maxName) {
      return 'Use at most ${AuthFormScreen.maxName} characters.';
    }
    return null;
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Enter your email.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Enter a valid email address.';
    }
    return _emailError;
  }

  String? _validatePassword(String? value) {
    if ((value ?? '').length < AuthFormScreen.minPassword) {
      return 'Use at least ${AuthFormScreen.minPassword} characters.';
    }
    return null;
  }

  Future<void> _submit() async {
    _emailError = null;
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    final name = _name.text.trim();
    final username = UsersApi.cleanUsername(_username.text);
    final email = _email.text.trim();
    setState(() => _busy = true);
    try {
      if (_profileStep) {
        await auth.completeProfile(name: name, username: username);
      } else if (_mode == _Mode.signIn) {
        await auth.signIn(email: email, password: _password.text);
      } else {
        await auth.signUp(
          name: name,
          username: username,
          email: email,
          password: _password.text,
        );
      }
      if (!mounted) return;
      final session = auth.session;
      if (auth.needsProfile || session == null) {
        setState(() => _profileStep = true);
        return;
      }
      Navigator.pushNamedAndRemoveUntil(
        context,
        homeRouteFor(session),
        (_) => false,
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      if (e.code == 'INVALID_EMAIL') {
        _emailError = e.message;
        _formKey.currentState!.validate();
      } else if (e.code == AuthException.usernameTaken) {
        setState(() {
          _usernameTaken = true;
          _usernameNote = null;
        });
        _formKey.currentState!.validate();
      } else {
        _showError(e.message);
      }
    } on http.ClientException {
      _showError(const AuthException(AuthException.network).message);
    } on Object {
      _showError(const AuthException('UNKNOWN').message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) {
    if (mounted) setState(() => _error = message);
  }

  /// Forgot password: asks for the email, then Firebase sends the link.
  Future<void> _forgotPassword() async {
    final sent = await showDialog<String>(
      context: context,
      builder: (_) => _ResetPasswordDialog(
        email: _email.text.trim(),
        send: context.read<AuthProvider>().sendPasswordReset,
        validateEmail: _validateEmail,
      ),
    );
    if (sent == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'If $sent has an account, a reset link is on its way. '
            'Check your email.',
          ),
        ),
      );
  }

  String get _heading {
    if (_profileStep) return 'Finish your profile';
    return _mode == _Mode.signIn ? 'Welcome back' : 'Create your account';
  }

  String get _intro {
    if (_profileStep) {
      return _asksName
          ? 'Your account is ready, but your profile was not saved. '
                'Add your name and a username to continue.'
          : 'Pick a username, so friends can find you and send you '
                'friend requests.';
    }
    if (_mode == _Mode.signIn) {
      return 'Venue managers: sign in with the account the 5rooga team '
          'gave you.';
    }
    return 'Create an account to go out with friends.';
  }

  String get _buttonLabel {
    if (_profileStep) return _busy ? 'Saving…' : 'Save and continue';
    if (_mode == _Mode.signIn) return _busy ? 'Signing in…' : 'Sign in';
    return _busy ? 'Creating account…' : 'Create account';
  }

  @override
  Widget build(BuildContext context) {
    final demo = context.read<AuthProvider?>()?.isDemo ?? true;
    // The name step can't be left with Back: the account would be signed in
    // without a profile. Sign out is the way out.
    return PopScope(
      canPop: !_profileStep,
      child: Scaffold(
        body: SafeArea(
          child: demo ? const _DemoChoices() : _buildForm(context),
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    return Form(
      key: _formKey,
      child: ListView(
        padding: _pagePadding,
        children: [
          if (!_profileStep) ...[
            const _Brand(),
            const SizedBox(height: AppSpacing.xl),
          ],
          Text(_heading, style: context.text.headlineSmall),
          const SizedBox(height: AppSpacing.sm),
          Text(_intro, style: context.text.bodySmall),
          const SizedBox(height: AppSpacing.xl),
          if (!_profileStep) ...[
            SegmentedButton<_Mode>(
              segments: const [
                ButtonSegment(value: _Mode.signIn, label: Text('Sign in')),
                ButtonSegment(
                  value: _Mode.createAccount,
                  label: Text('Create account'),
                ),
              ],
              selected: {_mode},
              showSelectedIcon: false,
              onSelectionChanged: _busy
                  ? null
                  : (selected) => setState(() {
                      _mode = selected.single;
                      _emailError = null;
                      _error = null;
                    }),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_asksName) ...[
                    TextFormField(
                      key: const Key('name'),
                      controller: _name,
                      enabled: !_busy,
                      decoration: const InputDecoration(
                        labelText: 'Name',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      textCapitalization: TextCapitalization.words,
                      textInputAction: _profileStep
                          ? TextInputAction.done
                          : TextInputAction.next,
                      autofillHints: const [AutofillHints.name],
                      validator: _validateName,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                  if (_asksUsername) ...[
                    TextFormField(
                      key: const Key('username'),
                      controller: _username,
                      enabled: !_busy,
                      decoration: InputDecoration(
                        labelText: 'Username',
                        prefixIcon: const Icon(Icons.alternate_email),
                        helperText:
                            _usernameNote ??
                            'Lowercase letters, numbers and _ (3-20)',
                        errorText: _usernameTaken
                            ? 'That username is taken.'
                            : null,
                      ),
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: _profileStep
                          ? TextInputAction.done
                          : TextInputAction.next,
                      autofillHints: const [AutofillHints.newUsername],
                      onChanged: _onUsernameChanged,
                      validator: _validateUsername,
                    ),
                    if (!_profileStep) const SizedBox(height: AppSpacing.lg),
                  ],
                  if (!_profileStep) ...[
                    TextFormField(
                      key: const Key('email'),
                      controller: _email,
                      enabled: !_busy,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.mail_outline),
                      ),
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      onChanged: (_) => _emailError = null,
                      validator: _validateEmail,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    TextFormField(
                      key: const Key('password'),
                      controller: _password,
                      enabled: !_busy,
                      obscureText: _hidePassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        helperText: _mode == _Mode.createAccount
                            ? 'At least ${AuthFormScreen.minPassword} '
                                  'characters'
                            : null,
                        suffixIcon: IconButton(
                          tooltip: _hidePassword
                              ? 'Show password'
                              : 'Hide password',
                          icon: Icon(
                            _hidePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () =>
                              setState(() => _hidePassword = !_hidePassword),
                        ),
                      ),
                      textInputAction: TextInputAction.done,
                      autofillHints: [
                        _mode == _Mode.signIn
                            ? AutofillHints.password
                            : AutofillHints.newPassword,
                      ],
                      onFieldSubmitted: (_) {
                        if (!_busy) _submit();
                      },
                      validator: _validatePassword,
                    ),
                    if (_mode == _Mode.signIn)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(
                              AppSizes.minTouchTarget,
                              AppSizes.minTouchTarget,
                            ),
                          ),
                          onPressed: _busy ? null : _forgotPassword,
                          child: const Text('Forgot password?'),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          if (_error != null) ...[
            _ErrorBox(_error!),
            const SizedBox(height: AppSpacing.lg),
          ],
          SizedBox(
            width: double.infinity,
            height: AppSizes.buttonHeight,
            child: FilledButton(
              onPressed: _busy ? null : _submit,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_busy) ...[
                    SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                  ],
                  Flexible(child: Text(_buttonLabel)),
                ],
              ),
            ),
          ),
          if (_profileStep) ...[
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(AppSizes.minTouchTarget),
              ),
              onPressed: _busy ? null : () => signOutAndLeave(context),
              child: const Text('Sign out'),
            ),
          ],
        ],
      ),
    );
  }
}

const _pagePadding = EdgeInsets.fromLTRB(
  AppSpacing.screen,
  AppSpacing.xl,
  AppSpacing.screen,
  AppSpacing.xl,
);

/// The header: the logo, the app's name and its promise.
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: context.colors.primary,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
                child: Icon(
                  Icons.receipt_long,
                  size: 30,
                  color: context.colors.onPrimary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Text(
              '5rooga',
              style: context.text.headlineMedium?.copyWith(
                color: context.colors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Split the bill, not the friendship.',
          style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Everyone orders in the app, and the bill splits itself, exact to '
          'the pound.',
          style: context.text.bodyMedium?.copyWith(
            fontWeight: FontWeight.w400,
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// An error under the form, with an icon so it isn't shown by colour alone.
class _ErrorBox extends StatelessWidget {
  const _ErrorBox(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: context.colors.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, color: context.colors.error),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                message,
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.error,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Forgot password: one email field and Send. Closes with the email the
/// link was sent to.
class _ResetPasswordDialog extends StatefulWidget {
  const _ResetPasswordDialog({
    required this.email,
    required this.send,
    required this.validateEmail,
  });

  final String email;
  final Future<void> Function(String email) send;
  final String? Function(String?) validateEmail;

  @override
  State<_ResetPasswordDialog> createState() => _ResetPasswordDialogState();
}

class _ResetPasswordDialogState extends State<_ResetPasswordDialog> {
  late final _email = TextEditingController(text: widget.email);
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    final invalid = widget.validateEmail(email);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.send(email);
      if (mounted) Navigator.pop(context, email);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object {
      if (mounted) {
        setState(() => _error = const AuthException('UNKNOWN').message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reset your password'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "We'll email you a link to choose a new password.",
            style: context.text.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.lg),
          TextField(
            key: const Key('resetEmail'),
            controller: _email,
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(
              labelText: 'Email',
              prefixIcon: const Icon(Icons.mail_outline),
              errorText: _error,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) {
              if (!_busy) _send();
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _send,
          child: Text(_busy ? 'Sending…' : 'Send link'),
        ),
      ],
    );
  }
}

/// Demo mode: no Firebase to sign in to, so you enter as the demo member
/// (Youssef) or the demo venue (Café Nile).
class _DemoChoices extends StatelessWidget {
  const _DemoChoices();

  @override
  Widget build(BuildContext context) {
    void open(String route) => Navigator.pushReplacementNamed(context, route);

    return ListView(
      padding: _pagePadding,
      children: [
        const _Brand(),
        const SizedBox(height: AppSpacing.xl),
        Text(
          'Demo version: nothing is saved online.',
          style: context.text.bodySmall,
        ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton.icon(
          onPressed: () => open(Routes.home),
          icon: const Icon(Icons.groups_outlined),
          label: const Text('Try the demo as Youssef'),
        ),
        const SizedBox(height: AppSpacing.md),
        OutlinedButton.icon(
          onPressed: () => open(Routes.manage),
          icon: const Icon(Icons.storefront_outlined),
          label: const Text('Try the demo as Café Nile'),
        ),
      ],
    );
  }
}
