import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../widgets/flip_digits.dart';
import '../../widgets/state_message.dart';

/// Pieces shared by the sign-in, sign-up and profile pages: the navy
/// header, the step bar, the field checks, labelled fields, the password
/// field, the error banner and the main button.

/// Shortest password Firebase accepts.
const minPassword = 6;

/// Longest name.
const maxName = 40;

/// The design's screen edge.
const authEdge = 20.0;

const authPagePadding = EdgeInsets.fromLTRB(authEdge, 8, authEdge, 24);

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

/// The navy header of the sign-in page: "5ROOGA" on the flip board, the
/// promise, and the four steps of an outing. It runs under the status bar.
class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    const promise = 'Plan the outing.\nSplit the bill to the pound.';
    return Container(
      color: md.scoreboard,
      padding: EdgeInsetsDirectional.fromSTEB(
        authEdge,
        MediaQuery.paddingOf(context).top + 44,
        authEdge,
        26,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FlipDigits(
            '5ROOGA',
            size: FlipSize.l,
            semanticsLabel: '5rooga',
          ),
          const SizedBox(height: 14),
          Text(
            promise.toUpperCase(),
            semanticsLabel: promise,
            style: context
                .amountStyle(26, color: md.onScoreboard)
                .copyWith(height: 1.1),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (i, step) in const [
                'Vote',
                'Order',
                'Book',
                'Split',
              ].indexed)
                _TickerStep(number: i + 1, label: step),
            ],
          ),
        ],
      ),
    );
  }
}

/// "1 VOTE": one step in the header's ticker.
class _TickerStep extends StatelessWidget {
  const _TickerStep({required this.number, required this.label});

  final int number;
  final String label;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final style = context
        .amountStyle(13, color: md.scoreboardMuted, weight: FontWeight.w600)
        .copyWith(letterSpacing: 13 * .1);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: md.onScoreboard.withValues(alpha: .25)),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$number ',
              style: style.copyWith(color: md.amber),
            ),
            TextSpan(text: label.toUpperCase()),
          ],
        ),
        semanticsLabel: '$number $label',
        style: style,
      ),
    );
  }
}

/// "STEP 1 OF 2" over a two-part progress bar (amber for the steps done).
class AuthSteps extends StatelessWidget {
  const AuthSteps({super.key, required this.step, this.of = 2});

  final int step;
  final int of;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return Semantics(
      label: 'Step $step of $of',
      container: true,
      child: ExcludeSemantics(
        child: Row(
          children: [
            for (var i = 0; i < of; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: i < step ? md.amber : md.fill,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A page heading in big condensed capitals (the design's `ttl l`).
class AuthTitle extends StatelessWidget {
  const AuthTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        semanticsLabel: text,
        style: context.amountStyle(38).copyWith(height: 1),
      ),
    );
  }
}

/// A field with its label above it, like the design's forms. [extra] is
/// an optional note after the label ("· optional", " *").
class AuthField extends StatelessWidget {
  const AuthField({
    super.key,
    required this.label,
    required this.child,
    this.extra,
  });

  final String label;
  final Widget child;
  final InlineSpan? extra;

  @override
  Widget build(BuildContext context) {
    final extra = this.extra;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(text: label, children: [?extra]),
          style: context.text.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: context.colors.onSurface,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

/// " · optional" after a field label, in the secondary colour.
TextSpan optionalNote(BuildContext context) => TextSpan(
  text: ' · optional',
  style: TextStyle(
    fontWeight: FontWeight.w400,
    color: context.colors.onSurfaceVariant,
  ),
);

/// A small prefix inside a field, e.g. "@" or "+20".
Widget fieldPrefix(BuildContext context, String text) => Padding(
  padding: const EdgeInsetsDirectional.only(start: 14, end: 6),
  child: Text(
    text,
    style: context.amountStyle(
      16,
      color: context.colors.onSurfaceVariant,
      weight: FontWeight.w500,
    ),
  ),
);

/// Fits [fieldPrefix] without the default 48 dp icon box.
const fieldPrefixConstraints = BoxConstraints(minWidth: 0, minHeight: 0);

/// A password field with its label above and a show/hide button.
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
    return AuthField(
      label: widget.label,
      child: TextFormField(
        controller: widget.controller,
        enabled: widget.enabled,
        obscureText: _hide,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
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
          widget.newPassword
              ? AutofillHints.newPassword
              : AutofillHints.password,
        ],
        onFieldSubmitted: (_) => widget.onSubmitted?.call(),
        validator: widget.validator,
      ),
    );
  }
}

/// An error on an auth page: the red banner with an icon, so it isn't
/// shown by colour alone.
class AuthErrorBox extends StatelessWidget {
  const AuthErrorBox(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => ErrorBanner(message: message);
}

/// The main green button, full width, with a spinner while [busy].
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
    final scheme = context.colors;
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        // While busy it stays green (slightly faded), as in the design.
        style: FilledButton.styleFrom(
          disabledBackgroundColor: scheme.primary.withValues(alpha: .85),
          disabledForegroundColor: scheme.onPrimary,
        ),
        onPressed: busy ? null : onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy) ...[
              SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: scheme.onPrimary,
                ),
              ),
              const SizedBox(width: 8),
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
        Text(
          question,
          style: context.text.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        AuthLinkButton(label: action, onPressed: onPressed),
      ],
    );
  }
}

/// A text button in plain Barlow (not condensed caps), like the design's
/// "Forgot password?" and "Sign in" links.
class AuthLinkButton extends StatelessWidget {
  const AuthLinkButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.fontSize = 14,
  });

  final String label;
  final VoidCallback? onPressed;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        textStyle: context.text.bodyLarge?.copyWith(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      onPressed: onPressed,
      child: Text(label),
    );
  }
}
