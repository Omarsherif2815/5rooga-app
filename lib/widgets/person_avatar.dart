import 'package:flutter/material.dart';

import '../services/cloudinary_api.dart';
import '../theme/app_theme.dart';

/// A 36 dp circle with the first letter of the name, in the person's colour.
/// With a [photoUrl] it shows that photo instead, and falls back to the
/// letter while it loads or when it can't be loaded.
///
/// The name is usually written right next to it, so the avatar itself is
/// hidden from screen readers.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.name,
    required this.colorIndex,
    this.size = 36,
    this.photoUrl,
  }) : icon = null;

  /// A neutral avatar with an icon instead of a letter (e.g. a gift for a
  /// birthday).
  const PersonAvatar.icon({
    super.key,
    required IconData this.icon,
    this.size = 36,
  }) : name = '',
       colorIndex = 0,
       photoUrl = null;

  final String name;

  /// Position in the group; colours repeat after 3.
  final int colorIndex;
  final IconData? icon;
  final double size;

  /// A Cloudinary `https://` photo; a small square copy of it is loaded.
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    final background = icon != null
        ? context.colors.surfaceContainer
        : context.appColors.person(colorIndex);
    final foreground = icon != null
        ? context.colors.onSurfaceVariant
        : context.appColors.onPerson(colorIndex);

    final circle = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      child: icon != null
          ? Icon(icon, size: size * 0.5, color: foreground)
          : Text(
              name.isEmpty ? '?' : name.characters.first.toUpperCase(),
              style: context.text.titleMedium?.copyWith(color: foreground),
            ),
    );

    final photoUrl = this.photoUrl;
    if (photoUrl == null || !photoUrl.startsWith('https://')) {
      return ExcludeSemantics(child: circle);
    }
    final px = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
    return ExcludeSemantics(
      child: ClipOval(
        child: Image.network(
          CloudinaryApi.thumb(photoUrl, px),
          width: size,
          height: size,
          fit: BoxFit.cover,
          // The letter shows until the photo arrives, and stays if it fails.
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) =>
              frame == null ? circle : child,
          errorBuilder: (context, error, stack) => circle,
        ),
      ),
    );
  }
}
