import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../models/app_user.dart';
import '../../providers/auth_provider.dart';
import '../../router.dart';
import '../../services/auth_api.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';

/// Sign in, or create an account, with email and password (live mode).
///
/// Welcome opens it with the role the person picked (route arguments:
/// [UserRole], member by default). Creating an account uses that role;
/// signing in ignores it, because the database already knows the role.
///
/// When the account exists but its profile could not be saved (e.g. the
/// phone went offline after sign-up), the same screen asks for the name
/// and role once more ([AuthProvider.needsProfile]). The route guards open
/// it for every page while that is so (also after a restart), and the step
/// can only be left by saving or signing out.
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
  final _email = TextEditingController();
  final _password = TextEditingController();

  _Mode _mode = _Mode.createAccount;
  UserRole _role = UserRole.member;
  bool _roleRead = false;

  /// True when only the name and role are still missing.
  bool _profileStep = false;
  bool _busy = false;
  bool _hidePassword = true;

  /// An email error from Firebase (`INVALID_EMAIL`), shown under the field.
  String? _emailError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_roleRead) return;
    _roleRead = true;
    final argument = ModalRoute.of(context)?.settings.arguments;
    if (argument is UserRole) _role = argument;
    // Opened by the route guards for an account without a profile.
    final auth = context.read<AuthProvider?>();
    if (auth != null && auth.isSignedIn && auth.needsProfile) {
      _profileStep = true;
      if (argument is! UserRole) _role = auth.session!.role;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  bool get _asksName => _profileStep || _mode == _Mode.createAccount;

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
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    final name = _name.text.trim();
    final email = _email.text.trim();
    setState(() => _busy = true);
    try {
      if (_profileStep) {
        await auth.completeProfile(name: name, role: _role);
      } else if (_mode == _Mode.signIn) {
        await auth.signIn(email: email, password: _password.text);
      } else {
        await auth.signUp(
          name: name,
          email: email,
          password: _password.text,
          role: _role,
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
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String get _heading {
    if (_profileStep) return 'Finish your profile';
    return _mode == _Mode.signIn ? 'Welcome back' : 'Create your account';
  }

  String get _intro {
    if (_profileStep) {
      return 'Your account is ready, but your profile was not saved. '
          'Add your name to continue.';
    }
    if (_mode == _Mode.signIn) {
      return 'Sign in with your email and password.';
    }
    return _role == UserRole.venueManager
        ? 'You are signing up as a venue manager.'
        : 'You are signing up to go out with friends.';
  }

  String get _buttonLabel {
    if (_profileStep) return _busy ? 'Saving…' : 'Save and continue';
    if (_mode == _Mode.signIn) return _busy ? 'Signing in…' : 'Sign in';
    return _busy ? 'Creating account…' : 'Create account';
  }

  @override
  Widget build(BuildContext context) {
    // The name and role step can't be left with Back: the account would be
    // signed in without a profile. Sign out is the way out.
    return PopScope(canPop: !_profileStep, child: _buildPage(context));
  }

  Widget _buildPage(BuildContext context) {
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: !_profileStep),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.sm,
              AppSpacing.screen,
              AppSpacing.xl,
            ),
            children: [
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
                          decoration: const InputDecoration(labelText: 'Name'),
                          textCapitalization: TextCapitalization.words,
                          textInputAction: _profileStep
                              ? TextInputAction.done
                              : TextInputAction.next,
                          autofillHints: const [AutofillHints.name],
                          validator: _validateName,
                        ),
                        if (!_profileStep)
                          const SizedBox(height: AppSpacing.lg),
                      ],
                      if (!_profileStep) ...[
                        TextFormField(
                          key: const Key('email'),
                          controller: _email,
                          enabled: !_busy,
                          decoration: const InputDecoration(labelText: 'Email'),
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
                              onPressed: () => setState(
                                () => _hidePassword = !_hidePassword,
                              ),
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
                      ],
                    ],
                  ),
                ),
              ),
              if (_profileStep) ...[
                const SizedBox(height: AppSpacing.lg),
                Text('I use 5rooga to', style: context.text.titleSmall),
                const SizedBox(height: AppSpacing.sm),
                SegmentedButton<UserRole>(
                  segments: const [
                    ButtonSegment(
                      value: UserRole.member,
                      label: Text('Go out'),
                      icon: Icon(Icons.groups_outlined),
                    ),
                    ButtonSegment(
                      value: UserRole.venueManager,
                      label: Text('Manage a venue'),
                      icon: Icon(Icons.storefront_outlined),
                    ),
                  ],
                  selected: {_role},
                  showSelectedIcon: false,
                  onSelectionChanged: _busy
                      ? null
                      : (selected) => setState(() => _role = selected.single),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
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
        ),
      ),
    );
  }
}
