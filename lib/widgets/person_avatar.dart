import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A 36 dp circle with the first letter of the name, in the person's colour.
///
/// The name is usually written right next to it, so the avatar itself is
/// hidden from screen readers.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.name,
    required this.colorIndex,
    this.size = 36,
  }) : icon = null;

  /// A neutral avatar with an icon instead of a letter (e.g. a gift for a
  /// birthday).
  const PersonAvatar.icon({
    super.key,
    required IconData this.icon,
    this.size = 36,
  }) : name = '',
       colorIndex = 0;

  final String name;

  /// Position in the group; colours repeat after 3.
  final int colorIndex;
  final IconData? icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    final background = icon != null
        ? context.colors.surfaceContainer
        : context.appColors.person(colorIndex);
    final foreground = icon != null
        ? context.colors.onSurfaceVariant
        : context.appColors.onPerson(colorIndex);

    return ExcludeSemantics(
      child: Container(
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
      ),
    );
  }
}
