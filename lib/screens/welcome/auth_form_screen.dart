import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../router.dart';
import '../../services/auth_api.dart';
import '../../services/users_api.dart';
import '../../theme/app_theme.dart';
import 'auth_widgets.dart';

/// The first page (`/auth`): sign in with email and password.
///
/// At the end of the card, "Don't have an account? Create new account"
/// opens the sign-up page ([Routes.signUp]). Only members create an
/// account; venue managers sign in with the account the admin made for them
/// (README), and the app reads the role from `users/{uid}` to open the
/// right home ([homeRouteFor]).
///
/// Errors show above the button; "Forgot password?" asks Firebase to email
/// a reset link ([AuthProvider.sendPasswordReset]).
///
/// When the account exists but its profile could not be saved (e.g. the
/// phone went offline after sign-up), or it was made before usernames, the
/// same page asks for what is missing ([AuthProvider.needsProfile]). The
/// route guards open it for every page while that is so (also after a
/// restart), and the step can only be left by saving or signing out.
///
/// In demo mode (no Firebase set up) there is nothing to sign in to, so it
/// shows two buttons instead: try the demo as Youssef or as Café Nile.
class AuthFormScreen extends StatefulWidget {
  const AuthFormScreen({super.key});

  @override
  State<AuthFormScreen> createState() => _AuthFormScreenState();
}

class _AuthFormScreenState extends State<AuthFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _started = false;

  /// True when only the profile (name and/or username) is still missing.
  bool _profileStep = false;

  /// What the username check found: "Available", or null while it hasn't
  /// answered (or the text isn't a username).
  String? _usernameNote;
  bool _usernameTaken = false;
  Timer? _usernameTimer;
  bool _busy = false;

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
    // Opened by the route guards (or after sign-up) for an account without
    // a profile.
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

  bool get _asksName => context.read<AuthProvider>().needsName;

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
        // Offline: the check runs again when the profile is saved.
      }
    });
  }

  String? _validateEmail(String? value) => validateEmail(value) ?? _emailError;

  Future<void> _submit() async {
    _emailError = null;
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    setState(() => _busy = true);
    try {
      if (_profileStep) {
        await auth.completeProfile(
          name: _name.text.trim(),
          username: UsersApi.cleanUsername(_username.text),
        );
      } else {
        await auth.signIn(email: _email.text.trim(), password: _password.text);
      }
      if (!mounted) return;
      if (auth.needsProfile || auth.session == null) {
        setState(() => _profileStep = true);
        return;
      }
      // "Complete your profile" for a member without a mobile, otherwise
      // the role's home.
      Navigator.pushNamedAndRemoveUntil(
        context,
        nextRouteAfterAuth(auth),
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
        validateEmail: validateEmail,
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

  @override
  Widget build(BuildContext context) {
    final demo = context.read<AuthProvider?>()?.isDemo ?? true;
    // The profile step can't be left with Back: the account would be signed
    // in without a profile. Sign out is the way out.
    return PopScope(
      canPop: !_profileStep,
      child: Scaffold(
        body: demo
            ? const _DemoChoices()
            : _profileStep
            ? SafeArea(child: _buildProfileStep(context))
            : _buildSignIn(context),
      ),
    );
  }

  Widget _buildSignIn(BuildContext context) {
    const gap = SizedBox(height: 14);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Light status bar icons on the navy header.
      value: SystemUiOverlayStyle.light,
      child: Form(
        key: _formKey,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const AuthHeader(),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(authEdge, 22, authEdge, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null) ...[AuthErrorBox(_error!), gap],
                    AuthField(
                      label: 'Email',
                      child: TextFormField(
                        key: const Key('email'),
                        controller: _email,
                        enabled: !_busy,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        onChanged: (_) => _emailError = null,
                        validator: _validateEmail,
                      ),
                    ),
                    gap,
                    PasswordField(
                      key: const Key('password'),
                      controller: _password,
                      enabled: !_busy,
                      validator: validatePassword,
                      onSubmitted: () {
                        if (!_busy) _submit();
                      },
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: AuthLinkButton(
                        label: 'Forgot password?',
                        fontSize: 15,
                        onPressed: _busy ? null : _forgotPassword,
                      ),
                    ),
                    const SizedBox(height: 4),
                    AuthSubmitButton(
                      label: _busy ? 'Signing in…' : 'Sign in',
                      busy: _busy,
                      onPressed: _submit,
                    ),
                    gap,
                    Text(
                      'Venue managers: sign in with the account the 5rooga '
                      'team gave you.',
                      style: context.text.bodySmall?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 24),
                    AuthSwitchLink(
                      question: "Don't have an account?",
                      action: 'Create new account',
                      onPressed: _busy
                          ? null
                          : () => Navigator.pushNamed(context, Routes.signUp),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileStep(BuildContext context) {
    final asksName = _asksName;
    const gap = SizedBox(height: 14);
    final available = _usernameNote != null && !_usernameTaken;
    final ok = context.matchDay.ok;
    return Form(
      key: _formKey,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: authPagePadding,
              children: [
                SizedBox(
                  height: 48,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text('STEP 1 OF 2', style: context.overline()),
                  ),
                ),
                const AuthSteps(step: 1),
                gap,
                const AuthTitle('Finish your profile'),
                const SizedBox(height: 8),
                Text(
                  asksName
                      ? 'Your account is ready, but your profile was not '
                            'saved. Add your name and a username to continue.'
                      : 'Pick a username, so friends can find you and send '
                            'you friend requests.',
                  style: context.text.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                gap,
                if (asksName) ...[
                  AuthField(
                    label: 'Name',
                    child: TextFormField(
                      key: const Key('name'),
                      controller: _name,
                      enabled: !_busy,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.name],
                      validator: validateName,
                    ),
                  ),
                  gap,
                ],
                AuthField(
                  label: 'Username',
                  child: TextFormField(
                    key: const Key('username'),
                    controller: _username,
                    enabled: !_busy,
                    decoration: InputDecoration(
                      prefixIcon: fieldPrefix(context, '@'),
                      prefixIconConstraints: fieldPrefixConstraints,
                      suffixIcon: available
                          ? Icon(Icons.check_circle_outline, color: ok)
                          : null,
                      helperText:
                          _usernameNote ??
                          'Lowercase letters, numbers and _ (3-20)',
                      helperStyle: available
                          ? context.text.bodyMedium?.copyWith(color: ok)
                          : null,
                      errorText: _usernameTaken
                          ? 'That username is taken.'
                          : null,
                    ),
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.newUsername],
                    onChanged: _onUsernameChanged,
                    validator: _validateUsername,
                  ),
                ),
                if (_error != null) ...[gap, AuthErrorBox(_error!)],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuthSubmitButton(
                  label: _busy ? 'Saving…' : 'Save and continue',
                  busy: _busy,
                  onPressed: _submit,
                ),
                Center(
                  child: AuthLinkButton(
                    label: 'Sign out',
                    onPressed: _busy ? null : () => signOutAndLeave(context),
                  ),
                ),
              ],
            ),
          ),
        ],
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
          const SizedBox(height: 16),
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

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const AuthHeader(),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(authEdge, 22, authEdge, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Demo version: nothing is saved online.',
                    style: context.text.bodyMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => open(Routes.home),
                    icon: const Icon(Icons.groups_outlined),
                    label: const Text('Try the demo as Youssef'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: context.colors.surfaceContainerLowest,
                      foregroundColor: context.colors.onSurface,
                    ),
                    onPressed: () => open(Routes.manage),
                    icon: const Icon(Icons.storefront_outlined),
                    label: const Text('Try the demo as Café Nile'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
