import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/user_provider.dart';
import '../../router.dart';
import '../../theme/app_theme.dart';
import '../../widgets/edit_profile_sheet.dart'
    show maxNoteLength, validatePhone;
import '../../widgets/person_avatar.dart';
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

  /// The camera badge on the avatar: asks camera or gallery, then uploads
  /// the photo and says how it went.
  Future<void> _addPhoto() async {
    final users = context.read<UserProvider>();
    final path = await choosePhoto(context, widget.pickPhoto);
    if (path == null || !mounted) return;
    String message;
    try {
      await users.setPhoto(path);
      message = 'Profile photo updated.';
    } on http.ClientException {
      message = 'No internet connection.';
    } on Exception {
      message = "Couldn't upload the photo. Try again.";
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 14);
    final scheme = context.colors;
    final md = context.matchDay;
    final chipLabel = context
        .amountStyle(14, weight: FontWeight.w600)
        .copyWith(letterSpacing: 14 * .06);
    // Back can't skip this page; Sign out is the way out.
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 8, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('STEP 2 OF 2', style: context.overline()),
                      ),
                      AuthLinkButton(
                        label: 'Sign out',
                        fontSize: 15,
                        onPressed: _busy
                            ? null
                            : () => signOutAndLeave(context),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: authPagePadding,
                    children: [
                      const AuthSteps(step: 2),
                      gap,
                      const AuthTitle('One more thing'),
                      gap,
                      _KitCard(onAddPhoto: _busy ? null : _addPhoto),
                      gap,
                      AuthField(
                        label: 'Mobile number',
                        extra: TextSpan(
                          text: ' *',
                          style: TextStyle(color: md.err),
                        ),
                        child: TextFormField(
                          key: const Key('mobile'),
                          controller: _mobile,
                          enabled: !_busy,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [
                            AutofillHints.telephoneNumberNational,
                          ],
                          validator: validatePhone,
                          style: context.amountStyle(
                            17,
                            weight: FontWeight.w500,
                          ),
                          decoration: InputDecoration(
                            hintText: '0101 234 5678',
                            prefixIcon: fieldPrefix(context, '+20'),
                            prefixIconConstraints: fieldPrefixConstraints,
                            helperText:
                                'Required. Venues you book with call this on '
                                'the day. Nobody else sees it.',
                            helperMaxLines: 3,
                            errorMaxLines: 3,
                          ),
                        ),
                      ),
                      gap,
                      AuthField(
                        label: 'Favourite places',
                        extra: optionalNote(context),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final kind in VenueKind.values)
                              _FavouriteChip(
                                label: kind.label,
                                style: chipLabel,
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
                      ),
                      gap,
                      AuthField(
                        label: 'Dietary notes',
                        extra: optionalNote(context),
                        child: TextFormField(
                          key: const Key('diet'),
                          controller: _diet,
                          enabled: !_busy,
                          minLines: 2,
                          maxLines: 4,
                          maxLength: maxNoteLength,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.done,
                          decoration: InputDecoration(
                            hintText: 'Allergic to peanuts. No spicy food.',
                            hintStyle: TextStyle(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) ...[
                        AuthErrorBox(_error!),
                        const SizedBox(height: 10),
                      ],
                      AuthSubmitButton(
                        label: _busy ? 'Saving…' : 'Save and continue',
                        busy: _busy,
                        onPressed: _save,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The navy card with the member's avatar (their kit colour, an amber
/// ring) and, when photos are set up, an amber camera badge to add one.
class _KitCard extends StatelessWidget {
  const _KitCard({required this.onAddPhoto});

  final VoidCallback? onAddPhoto;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final users = context.watch<UserProvider?>();
    final user = users?.user;
    final name = (user == null || user.name.trim().isEmpty)
        ? 'You'
        : user.firstName;
    final photos = users?.photosEnabled ?? false;
    final uploading = users?.uploadingPhoto ?? false;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: md.scoreboard,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            height: 92,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 4,
                  top: 4,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: md.amber,
                      shape: BoxShape.circle,
                    ),
                    child: PersonAvatar(
                      name: name,
                      colorIndex: 0,
                      size: 78,
                      photoUrl: user?.photoUrl,
                    ),
                  ),
                ),
                if (photos)
                  PositionedDirectional(
                    end: -10,
                    bottom: -10,
                    child: uploading
                        ? Semantics(
                            label: 'Uploading photo',
                            liveRegion: true,
                            child: SizedBox.square(
                              dimension: 48,
                              child: Center(
                                child: SizedBox.square(
                                  dimension: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: md.amber,
                                  ),
                                ),
                              ),
                            ),
                          )
                        : IconButton(
                            tooltip: user?.photoUrl == null
                                ? 'Add a photo'
                                : 'Change photo',
                            onPressed: onAddPhoto,
                            style: IconButton.styleFrom(
                              fixedSize: const Size(48, 48),
                              padding: const EdgeInsets.all(7),
                            ),
                            icon: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: md.amber,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: md.scoreboard,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.photo_camera_outlined,
                                size: 18,
                                color: MatchDayColors.ink,
                              ),
                            ),
                          ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'YOUR KIT COLOUR · BLUE',
                  semanticsLabel: 'Your kit colour: blue',
                  style: context.overline(color: md.scoreboardMuted),
                ),
                const SizedBox(height: 4),
                Text(
                  name.toUpperCase(),
                  semanticsLabel: name,
                  style: context
                      .amountStyle(30, color: md.onScoreboard)
                      .copyWith(height: 1),
                ),
                const SizedBox(height: 4),
                Text(
                  'Photo is optional',
                  style: context.text.bodySmall?.copyWith(
                    color: md.scoreboardMuted,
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

/// A favourite place type: navy with amber text and a check when picked,
/// a card with a "+" otherwise.
class _FavouriteChip extends StatelessWidget {
  const _FavouriteChip({
    required this.label,
    required this.style,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final TextStyle style;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final scheme = context.colors;
    final foreground = selected ? md.amber : scheme.onSurface;
    return FilterChip(
      showCheckmark: false,
      selected: selected,
      onSelected: onSelected,
      avatar: Icon(
        selected ? Icons.check : Icons.add,
        size: 18,
        color: foreground,
      ),
      label: Text(label.toUpperCase(), semanticsLabel: label),
      labelStyle: style.copyWith(color: foreground),
      backgroundColor: scheme.surfaceContainerLowest,
      selectedColor: md.scoreboard,
      side: BorderSide(
        color: selected ? md.scoreboard : scheme.outlineVariant,
        width: 1.5,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
  }
}
