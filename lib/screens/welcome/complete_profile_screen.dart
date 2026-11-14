import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/user_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/edit_profile_sheet.dart'
    show maxNoteLength, validatePhone;
import '../../widgets/profile_photo_button.dart';
import 'auth_widgets.dart';

/// "Complete your profile" (`/complete-profile`, change #31), right after
/// the first sign-up, and once for an older member without a mobile.
///
/// The mobile number is required (an Egyptian one, e.g. 01012345678): the
/// venue calls it on the day, e.g. when someone is late. The photo,
/// favourite places and dietary notes are optional. The route guards show
/// this page for every page while [AuthProvider.needsMobile] is true, so
/// the member can only leave it by saving or signing out.
class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({
    super.key,
    this.pickPhoto = pickWithImagePicker,
  });

  /// How a photo is picked; tests pass a fake.
  final PhotoPicker pickPhoto;

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _mobile = TextEditingController();
  final _diet = TextEditingController();
  final _favourites = <String>{};
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _mobile.dispose();
    _diet.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    final users = context.read<UserProvider?>();
    final diet = _diet.text.trim();
    setState(() => _busy = true);
    try {
      await auth.saveMobile(
        phone: AppUser.cleanMobile(_mobile.text),
        diet: diet.isEmpty ? null : diet,
        favourites: _favourites,
      );
      if (!mounted) return;
      // Profile shows the new details.
      users?.load();
      Navigator.pushNamedAndRemoveUntil(
        context,
        nextRouteAfterAuth(auth),
        (_) => false,
      );
    } on http.ClientException {
      _showError('No internet connection. Try again.');
    } on Exception {
      _showError("Couldn't save your profile. Try again.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) {
    if (mounted) setState(() => _error = message);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: AppSpacing.lg);
    // Back can't skip this page; Sign out is the way out.
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: authPagePadding,
              children: [
                Text(
                  'Complete your profile',
                  style: context.text.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Add your mobile number so the places you book can call '
                  'you on the day, for example if you are running late.',
                  style: context.text.bodySmall,
                ),
                const SizedBox(height: AppSpacing.xl),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          key: const Key('mobile'),
                          controller: _mobile,
                          enabled: !_busy,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [
                            AutofillHints.telephoneNumberNational,
                          ],
                          validator: validatePhone,
                          decoration: const InputDecoration(
                            labelText: 'Mobile number',
                            hintText: '01012345678',
                            helperText: 'Required. An Egyptian mobile number.',
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                        ),
                        gap,
                        Text(
                          'Photo (optional)',
                          style: context.text.titleSmall,
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: ProfilePhotoButton(
                            pickPhoto: widget.pickPhoto,
                          ),
                        ),
                        gap,
                        Text(
                          'Favourite places (optional)',
                          style: context.text.titleSmall,
                        ),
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
                          key: const Key('diet'),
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
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                if (_error != null) ...[
                  AuthErrorBox(_error!),
                  const SizedBox(height: AppSpacing.lg),
                ],
                AuthSubmitButton(
                  label: _busy ? 'Saving…' : 'Save and continue',
                  busy: _busy,
                  onPressed: _save,
                ),
                const SizedBox(height: AppSpacing.sm),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size.fromHeight(AppSizes.minTouchTarget),
                  ),
                  onPressed: _busy ? null : () => signOutAndLeave(context),
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
