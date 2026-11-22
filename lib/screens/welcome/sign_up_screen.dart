import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../router.dart';
import '../../services/auth_api.dart';
import '../../services/users_api.dart';
import '../../theme/app_theme.dart';
import 'auth_widgets.dart';

/// Create a member account (`/sign-up`, opened from the sign-in page).
///
/// Asks for the name, a unique username (3-20 lowercase letters, numbers
/// and `_`, checked as you type: "Available" / "Taken"), the email and the
/// password twice. "Already have an account? Sign in" goes back to the
/// sign-in page. Venue managers never sign up: the admin makes their
/// account.
///
/// After sign-up the member goes to "Complete your profile" (#31: they
/// can't continue without a mobile), then Home. If the profile could not
/// be saved (e.g. offline), the sign-in page's profile step opens instead.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  /// What the username check found: "Available", or null while it hasn't
  /// answered (or the text isn't a username).
  String? _usernameNote;
  bool _usernameTaken = false;
  Timer? _usernameTimer;
  bool _busy = false;

  /// An email error from Firebase (`INVALID_EMAIL`), shown under the field.
  String? _emailError;

  /// Any other error (email already used, no internet...), shown above the
  /// button.
  String? _error;

  @override
  void dispose() {
    _usernameTimer?.cancel();
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String? _validateUsername(String? value) {
    final error = UsersApi.usernameError(UsersApi.cleanUsername(value ?? ''));
    if (error != null) return error;
    return _usernameTaken ? 'That username is taken.' : null;
  }

  String? _validateEmail(String? value) => validateEmail(value) ?? _emailError;

  String? _validateConfirm(String? value) {
    if ((value ?? '').isEmpty) return 'Enter the password again.';
    if (value != _password.text) return "The passwords don't match.";
    return null;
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
        setState(() {
          _usernameTaken = owner != null;
          _usernameNote = _usernameTaken ? null : 'Available';
        });
      } on Exception {
        // Offline: the check runs again when the account is created.
      }
    });
  }

  Future<void> _submit() async {
    _emailError = null;
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    setState(() => _busy = true);
    try {
      await auth.signUp(
        name: _name.text.trim(),
        username: UsersApi.cleanUsername(_username.text),
        email: _email.text.trim(),
        password: _password.text,
      );
      if (!mounted) return;
      // Next is "Complete your profile" (change #31), or the sign-in page's
      // profile step when the profile wasn't saved.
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

  /// Back to the sign-in page (the page below, or a fresh one).
  void _toSignIn() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacementNamed(context, Routes.auth);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 13);
    final available = _usernameNote != null && !_usernameTaken;
    final ok = context.matchDay.ok;
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              // Back (to sign in) and the step.
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 20, 6),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      icon: const BackButtonIcon(),
                      onPressed: _busy ? null : _toSignIn,
                    ),
                    const Spacer(),
                    Text('STEP 1 OF 2', style: context.overline()),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: authPagePadding,
                  children: [
                    const AuthSteps(step: 1),
                    gap,
                    const AuthTitle('Join the squad'),
                    const SizedBox(height: 6),
                    Text(
                      'It takes a minute. Friends find you by your username.',
                      style: context.text.bodyMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    gap,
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
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.newUsername],
                        onChanged: _onUsernameChanged,
                        validator: _validateUsername,
                      ),
                    ),
                    gap,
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
                      helperText: 'At least $minPassword characters',
                      newPassword: true,
                      done: false,
                    ),
                    gap,
                    PasswordField(
                      key: const Key('confirmPassword'),
                      controller: _confirm,
                      enabled: !_busy,
                      validator: _validateConfirm,
                      label: 'Confirm password',
                      newPassword: true,
                      onSubmitted: () {
                        if (!_busy) _submit();
                      },
                    ),
                  ],
                ),
              ),
              // The bar: Create account, and the way back to sign in.
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null) ...[
                      AuthErrorBox(_error!),
                      const SizedBox(height: 10),
                    ],
                    AuthSubmitButton(
                      label: _busy ? 'Creating account…' : 'Create account',
                      busy: _busy,
                      onPressed: _submit,
                    ),
                    const SizedBox(height: 2),
                    AuthSwitchLink(
                      question: 'Already have an account?',
                      action: 'Sign in',
                      onPressed: _busy ? null : _toSignIn,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
