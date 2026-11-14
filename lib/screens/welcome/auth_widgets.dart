import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';

/// Pieces shared by the sign-in and the sign-up screens: the header, the
/// field checks, the password field, the error box and the main button.

/// Shortest password Firebase accepts.
const minPassword = 6;

/// Longest name.
const maxName = 40;

const authPagePadding = EdgeInsets.fromLTRB(
  AppSpacing.screen,
  AppSpacing.xl,
  AppSpacing.screen,
  AppSpacing.xl,
);

String? validateName(String? value) {
  final name = value?.trim() ?? '';
  if (name.isEmpty) return 'Enter your name.';
  if (name.length > maxName) return 'Use at most $maxName characters.';
  return null;
}

String? validateEmail(String? value) {
  final email = value?.trim() ?? '';
  if (email.isEmpty) return 'Enter your email.';
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    return 'Enter a valid email address.';
  }
  return null;
}

String? validatePassword(String? value) {
  if ((value ?? '').length < minPassword) {
    return 'Use at least $minPassword characters.';
  }
  return null;
}

/// The header: the logo, the app's name and its promise. [compact] leaves
/// out the promise (the sign-up screen).
class AuthBrand extends StatelessWidget {
  const AuthBrand({super.key, this.compact = false});

  final bool compact;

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
        if (!compact) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Split the bill, not the friendship.',
            style: context.text.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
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
      ],
    );
  }
}

/// A password field with a show/hide button.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.enabled,
    required this.validator,
    this.label = 'Password',
    this.helperText,
    this.newPassword = false,
    this.done = true,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final bool enabled;
  final String? Function(String?) validator;
  final String label;
  final String? helperText;

  /// True on sign-up, so the phone offers to save a new password.
  final bool newPassword;

  /// True for the last field (the keyboard shows Done, not Next).
  final bool done;
  final VoidCallback? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hide = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      enabled: widget.enabled,
      obscureText: _hide,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(
        labelText: widget.label,
        prefixIcon: const Icon(Icons.lock_outline),
        helperText: widget.helperText,
        suffixIcon: IconButton(
          tooltip: _hide ? 'Show password' : 'Hide password',
          icon: Icon(
            _hide ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          ),
          onPressed: () => setState(() => _hide = !_hide),
        ),
      ),
      textInputAction: widget.done
          ? TextInputAction.done
          : TextInputAction.next,
      autofillHints: [
        widget.newPassword ? AutofillHints.newPassword : AutofillHints.password,
      ],
      onFieldSubmitted: (_) => widget.onSubmitted?.call(),
      validator: widget.validator,
    );
  }
}

/// An error under the form, with an icon so it isn't shown by colour alone.
class AuthErrorBox extends StatelessWidget {
  const AuthErrorBox(this.message, {super.key});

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

/// The main button, full width, with a spinner while [busy].
class AuthSubmitButton extends StatelessWidget {
  const AuthSubmitButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: AppSizes.buttonHeight,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy) ...[
              SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
            ],
            Flexible(child: Text(label)),
          ],
        ),
      ),
    );
  }
}

/// "Don't have an account? Create new account": a question and a link
/// button, centred, wrapping on narrow phones.
class AuthSwitchLink extends StatelessWidget {
  const AuthSwitchLink({
    super.key,
    required this.question,
    required this.action,
    required this.onPressed,
  });

  final String question;
  final String action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(question, style: context.text.bodyMedium),
        TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(
              AppSizes.minTouchTarget,
              AppSizes.minTouchTarget,
            ),
          ),
          onPressed: onPressed,
          child: Text(action),
        ),
      ],
    );
  }
}
