import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../providers/user_provider.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';

/// The error shown under the name field, or null when [value] is a good
/// display name: required, 2 to 40 characters after trimming.
String? validateName(String? value) {
  final name = (value ?? '').trim();
  if (name.isEmpty) return 'Enter your name.';
  if (name.length < 2) return 'Your name needs at least 2 characters.';
  if (name.length > 40) return 'Your name can have at most 40 characters.';
  return null;
}

/// The error shown under the mobile field, or null when [value] is an
/// Egyptian mobile number ([AppUser.mobilePattern]; spaces and dashes are
/// fine). Members must have one (change #31): venues call it on the day.
String? validatePhone(String? value) {
  final phone = AppUser.cleanMobile(value ?? '');
  if (phone.isEmpty) return 'Enter your mobile number.';
  if (!AppUser.mobilePattern.hasMatch(phone)) {
    return 'Use an Egyptian mobile number, e.g. 01012345678.';
  }
  return null;
}

/// The longest bio and dietary note (the same as the database rules).
const maxNoteLength = 80;

/// "Edit profile": opens the Edit profile sheet
/// (members on Profile, managers on Venue settings).
class EditProfileButton extends StatelessWidget {
  const EditProfileButton({super.key});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      ),
      onPressed: () => showEditProfileSheet(context),
      icon: const Icon(Icons.edit_outlined),
      label: const Text('Edit profile'),
    );
  }
}

/// Shows the Edit profile sheet; on save it says "Profile saved.".
///
/// Everyone edits their name and sees their email (read-only); the
/// password is changed on its own sheet (change_password_sheet.dart).
/// Members also have a username (read-only), mobile (required),
/// bio, favourite kinds of places (used by the AI suggestions) and
/// dietary notes. The photo is changed on Profile itself.
Future<void> showEditProfileSheet(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => const _EditProfileSheet(),
  );
  if (saved == true) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Profile saved.')));
  }
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet();

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  final _form = GlobalKey<FormState>();
  late final AppUser _user = context.read<UserProvider>().user;
  late final _name = TextEditingController(text: _user.name);
  late final _phone = TextEditingController(text: _user.phone);
  late final _bio = TextEditingController(text: _user.bio);
  late final _diet = TextEditingController(text: _user.diet);
  late final _favourites = {..._user.favourites};
  String? _error;
  var _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _bio.dispose();
    _diet.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await context.read<UserProvider>().saveDetails(
        name: _name.text,
        phone: AppUser.cleanMobile(_phone.text),
        bio: _bio.text,
        diet: _diet.text,
        favourites: _favourites,
      );
      if (mounted) Navigator.pop(context, true);
      return;
    } on http.ClientException {
      error = 'No internet connection.';
    } on Exception {
      error = "Couldn't save your profile. Try again.";
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final member = !_user.isManager;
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
              Semantics(
                header: true,
                child: Text(
                  'EDIT PROFILE',
                  semanticsLabel: 'Edit profile',
                  style: context.text.headlineMedium,
                ),
              ),
              gap,
              TextFormField(
                controller: _name,
                enabled: !_busy,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                validator: validateName,
                decoration: InputDecoration(
                  labelText: 'Name',
                  helperText:
                      'Shown on your profile and in new outings you organize.',
                  errorText: _error,
                ),
              ),
              gap,
              if (member && _user.username != null) ...[
                _ReadOnly(label: 'Username', value: '@${_user.username}'),
                gap,
              ],
              _ReadOnly(label: 'Email', value: _user.email),
              if (member) ...[
                gap,
                TextFormField(
                  controller: _phone,
                  enabled: !_busy,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.telephoneNumberNational],
                  validator: validatePhone,
                  decoration: const InputDecoration(
                    labelText: 'Mobile number',
                    helperText: 'Venues you book can call you on it.',
                  ),
                ),
                gap,
                TextFormField(
                  controller: _bio,
                  enabled: !_busy,
                  maxLength: maxNoteLength,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'About you (optional)',
                    hintText: 'Padel every Friday',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Favourite places',
                  style: context.text.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Helps the AI suggest places you like.',
                  style: context.text.bodySmall?.copyWith(
                    color: context.matchDay.muted,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final kind in VenueKind.values)
                      _PlaceChip(
                        label: kind.label,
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
                  controller: _diet,
                  enabled: !_busy,
                  maxLength: maxNoteLength,
                  minLines: 2,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Dietary notes',
                    hintText: 'Allergic to peanuts. No spicy food, please.',
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: _busy ? null : _save,
                child: Text(_busy ? 'Saving…' : 'Save changes'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A favourite kind of place: navy with amber text and a check when picked
/// (the design's filter chip), outlined otherwise.
class _PlaceChip extends StatelessWidget {
  const _PlaceChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return FilterChip(
      label: Text(label.toUpperCase(), semanticsLabel: label),
      labelStyle: context
          .amountStyle(
            14,
            color: selected ? md.amber : context.colors.onSurface,
            weight: FontWeight.w600,
          )
          .copyWith(letterSpacing: 14 * .06),
      selected: selected,
      onSelected: onSelected,
      showCheckmark: true,
      checkmarkColor: md.amber,
      selectedColor: md.scoreboard,
      backgroundColor: context.colors.surfaceContainerLowest,
      side: BorderSide(color: selected ? md.scoreboard : md.line, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
  }
}

/// A field the user can see but not change (username, email).
class _ReadOnly extends StatelessWidget {
  const _ReadOnly({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          value,
          style: context.text.bodyLarge?.copyWith(
            color: context.matchDay.muted,
          ),
        ),
      ],
    );
  }
}
