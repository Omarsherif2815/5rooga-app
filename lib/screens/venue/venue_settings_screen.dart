import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../logic/money.dart';
import '../../providers/auth_provider.dart';
import '../../providers/user_provider.dart';
import '../../providers/venues_provider.dart';
import '../../router.dart';
import '../../services/cloudinary_api.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/edit_profile_sheet.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/profile_photo_button.dart';
import '../../widgets/venue_icon.dart';
import 'my_venue.dart';

/// The venue's rules for guests: ordering ahead and the deposit.
///
/// Signed in for real, it also shows the manager's account, with their
/// profile photo (the same control as a member's Profile).
class VenueSettingsScreen extends StatelessWidget {
  const VenueSettingsScreen({super.key, this.pickPhoto = pickWithImagePicker});

  /// How a profile photo is picked; tests pass a fake.
  final PhotoPicker pickPhoto;

  @override
  Widget build(BuildContext context) {
    final live = !(context.read<AuthProvider?>()?.isDemo ?? true);
    final venueId = myVenueId(context);
    final venues = context.watch<VenuesProvider>();
    final venue = venues.tryById(venueId);
    final actions = context.read<VenuesProvider>();
    if (venue == null) return const VenueNotLoaded(title: 'Venue');
    // Only the database's copy can be changed (see VenueReadOnlyNote).
    final canEdit = venues.canEdit;

    return Scaffold(
      appBar: AppBar(title: const Text('Venue')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          const VenueReadOnlyNote(),
          Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: context.colors.primaryContainer,
                foregroundColor: context.colors.onPrimaryContainer,
                child: Icon(venueIcon(venue.kind)),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(venue.name, style: context.text.headlineSmall),
                    Text(
                      '${venue.kind.label} · ${venue.area}',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (venues.canLocate || venues.canAddCoverPhoto) ...[
            const SizedBox(height: AppSpacing.xl),
            Text('Your page', style: context.text.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            _PlaceCard(venueId: venueId, pickPhoto: pickPhoto),
          ],
          const SizedBox(height: AppSpacing.xl),
          Text('Rules for guests', style: context.text.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Guests order ahead'),
                  subtitle: const Text(
                    'Everyone orders from your menu in the app before they '
                    'come.',
                  ),
                  value: venue.needsPreorder,
                  onChanged: canEdit
                      ? (v) => actions.setNeedsPreorder(venueId, v)
                      : null,
                ),
                const Divider(),
                ListTile(
                  title: const Text('Deposit per person'),
                  subtitle: Text(
                    venue.needsDeposit
                        ? '${venue.deposit.format()}. It comes off their share '
                              'of the bill.'
                        : 'No deposit',
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                  enabled: canEdit,
                  onTap: () async {
                    final value = await showDialog<Money>(
                      context: context,
                      builder: (context) =>
                          _DepositDialog(initial: venue.deposit),
                    );
                    if (value != null) {
                      actions.setDeposit(venueId, value);
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Changes apply to outings planned from now on.',
            style: context.text.bodySmall,
          ),
          if (live) ...[
            const SizedBox(height: AppSpacing.xl),
            Text('Your account', style: context.text.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            _AccountCard(pickPhoto: pickPhoto),
          ],
          const SizedBox(height: AppSpacing.xl),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
            ),
            onPressed: () => signOutAndLeave(context),
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }
}

/// Where the venue is (so guests see how far away it is) and its cover
/// photo (shown at the top of its page on Explore).
class _PlaceCard extends StatelessWidget {
  const _PlaceCard({required this.venueId, required this.pickPhoto});

  final String venueId;
  final PhotoPicker pickPhoto;

  static void _say(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _setLocation(BuildContext context) async {
    final ok = await context.read<VenuesProvider>().setLocationHere(venueId);
    if (!context.mounted) return;
    _say(
      context,
      ok
          ? 'Location saved. Guests now see how far away you are.'
          : 'Turn on location to set where your venue is.',
    );
  }

  Future<void> _changeCover(BuildContext context) async {
    final venues = context.read<VenuesProvider>();
    final path = await choosePhoto(context, pickPhoto);
    if (path == null || !context.mounted) return;
    try {
      await venues.setCoverPhoto(venueId, path);
      if (context.mounted) _say(context, 'Cover photo updated.');
    } on http.ClientException {
      if (context.mounted) _say(context, 'No internet connection.');
    } on Exception {
      if (context.mounted) {
        _say(context, "Couldn't upload the photo. Try again.");
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final venues = context.watch<VenuesProvider>();
    final venue = venues.tryById(venueId);
    if (venue == null) return const SizedBox.shrink();
    final canEdit = venues.canEdit;
    final hasLocation = venue.lat != null && venue.lng != null;
    final photo = venue.photoUrl;
    final cover = photo != null && photo.startsWith('https://') ? photo : null;
    final buttonStyle = TextButton.styleFrom(
      minimumSize: const Size(AppSizes.minTouchTarget, AppSizes.minTouchTarget),
    );
    const spinner = SizedBox.square(
      dimension: 24,
      child: CircularProgressIndicator(strokeWidth: 2),
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (venues.canLocate)
            ListTile(
              leading: const Icon(Icons.place_outlined),
              title: const Text('Location'),
              subtitle: Text(
                hasLocation
                    ? 'Set. Guests see how far away you are.'
                    : 'Not set. Tap while you are at the venue.',
              ),
              trailing: venues.locating
                  ? Semantics(label: 'Finding your location', child: spinner)
                  : TextButton(
                      style: buttonStyle,
                      onPressed: canEdit ? () => _setLocation(context) : null,
                      child: Text(hasLocation ? 'Update' : 'Use my location'),
                    ),
            ),
          if (venues.canLocate && venues.canAddCoverPhoto) const Divider(),
          if (venues.canAddCoverPhoto)
            ListTile(
              leading: cover != null
                  ? ExcludeSemantics(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.small),
                        child: Image.network(
                          CloudinaryApi.thumb(cover, 120),
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stack) =>
                              const Icon(Icons.image_outlined),
                        ),
                      ),
                    )
                  : const Icon(Icons.image_outlined),
              title: const Text('Cover photo'),
              subtitle: Text(
                cover != null
                    ? 'Shown at the top of your page.'
                    : 'No cover photo yet.',
              ),
              trailing: venues.uploadingCover
                  ? Semantics(label: 'Uploading photo', child: spinner)
                  : TextButton(
                      style: buttonStyle,
                      onPressed: canEdit ? () => _changeCover(context) : null,
                      child: Text(cover != null ? 'Change photo' : 'Add photo'),
                    ),
            ),
        ],
      ),
    );
  }
}

/// The manager's name, email and profile photo.
class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.pickPhoto});

  final PhotoPicker pickPhoto;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>().user;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            PersonAvatar(
              name: user.name.isEmpty ? user.email : user.name,
              colorIndex: 0,
              size: 56,
              photoUrl: user.photoUrl,
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (user.name.isNotEmpty)
                    Text(user.name, style: context.text.titleMedium),
                  Text(user.email, style: context.text.bodySmall),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const EditProfileButton(),
                      ProfilePhotoButton(pickPhoto: pickPhoto),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DepositDialog extends StatefulWidget {
  const _DepositDialog({required this.initial});

  final Money initial;

  @override
  State<_DepositDialog> createState() => _DepositDialogState();
}

class _DepositDialogState extends State<_DepositDialog> {
  late final _amount = TextEditingController(
    text: '${widget.initial.piastres ~/ 100}',
  );

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pounds = int.tryParse(_amount.text);
    return AlertDialog(
      title: const Text('Deposit per person'),
      content: TextField(
        controller: _amount,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: 'Amount',
          suffixText: 'EGP',
          helperText: '0 means no deposit',
          errorText: pounds == null ? 'Enter an amount' : null,
        ),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: pounds == null
              ? null
              : () => Navigator.pop(context, Money.egp(pounds)),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
