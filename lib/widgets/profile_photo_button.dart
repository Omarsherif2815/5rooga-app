import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../providers/user_provider.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';

/// Picks a photo from the camera or the gallery; null when cancelled.
typedef PhotoPicker = Future<String?> Function(ImageSource source);

/// Opens the phone's camera or gallery (`image_picker`).
Future<String?> pickWithImagePicker(ImageSource source) async {
  final picked = await ImagePicker().pickImage(
    source: source,
    maxWidth: 1080,
    imageQuality: 80,
  );
  return picked?.path;
}

/// Asks "Take a photo" or "Choose from gallery", then picks the photo with
/// [pickPhoto]. Returns its path, or null when cancelled. When the camera
/// or gallery can't be opened it says so in a SnackBar and returns null.
Future<String?> choosePhoto(BuildContext context, PhotoPicker pickPhoto) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo'),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return null;
  try {
    return await pickPhoto(source);
  } on PlatformException {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              "Couldn't open the camera or gallery. Check the app's "
              'permissions in your phone settings.',
            ),
          ),
        );
    }
    return null;
  }
}

/// "Add photo" / "Change photo" for the signed-in user's profile photo
/// (members on Profile, managers on Venue settings).
///
/// It asks camera or gallery, uploads the picked photo
/// ([UserProvider.setPhoto]) and says how it went. Shows a spinner while
/// uploading, a short note when Cloudinary isn't set up in a live build,
/// and nothing in demo mode.
class ProfilePhotoButton extends StatelessWidget {
  const ProfilePhotoButton({
    super.key,
    this.pickPhoto = pickWithImagePicker,
    this.color,
  });

  /// How a photo is picked; tests pass a fake.
  final PhotoPicker pickPhoto;

  /// Text colour instead of the theme's (amber on Profile's scoreboard).
  final Color? color;

  /// Asks camera or gallery, then uploads the picked photo.
  Future<void> _changePhoto(BuildContext context) async {
    final path = await choosePhoto(context, pickPhoto);
    if (path == null || !context.mounted) return;

    try {
      await context.read<UserProvider>().setPhoto(path);
      if (context.mounted) _say(context, 'Profile photo updated.');
    } on http.ClientException {
      if (context.mounted) _say(context, 'No internet connection.');
    } on Exception {
      if (context.mounted) {
        _say(context, 'Couldn\'t upload the photo. Try again.');
      }
    }
  }

  static void _say(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final userProvider = context.watch<UserProvider>();
    final live = !(context.read<AuthProvider?>()?.isDemo ?? true);
    if (!userProvider.photosEnabled) {
      if (!live) return const SizedBox.shrink();
      return Text(
        'Profile photos aren\'t set up yet.',
        style: context.text.bodySmall?.copyWith(color: color),
      );
    }
    if (userProvider.uploadingPhoto) {
      return Semantics(
        liveRegion: true,
        child: SizedBox(
          height: 48,
          child: Row(
            children: [
              SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: color),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Uploading photo…',
                style: context.text.bodyMedium?.copyWith(color: color),
              ),
            ],
          ),
        ),
      );
    }
    return TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: color,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      ),
      onPressed: () => _changePhoto(context),
      icon: const Icon(Icons.photo_camera_outlined),
      label: Text(
        userProvider.user.photoUrl != null ? 'Change photo' : 'Add photo',
      ),
    );
  }
}
