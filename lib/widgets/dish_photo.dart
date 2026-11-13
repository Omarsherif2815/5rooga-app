import 'dart:io';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/cloudinary_api.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';

/// A dish's photo, or a tidy placeholder in its section's colour when the
/// venue hasn't added one yet. Decoration only: the dish name is always
/// written next to it.
///
/// An `https://` photo (uploaded) is loaded from the network; any other
/// path is a file on this phone. Either way the placeholder shows when the
/// photo can't be loaded.
class DishPhoto extends StatelessWidget {
  const DishPhoto({
    super.key,
    required this.item,
    this.width,
    this.height,
    this.radius = AppRadius.control,
  });

  final MenuItem item;
  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final path = item.photoPath;
    final placeholder = _Placeholder(item: item);
    final Widget content;
    if (path == null) {
      content = placeholder;
    } else if (path.startsWith('https://')) {
      // Uploaded: the placeholder shows until the photo arrives, and stays
      // if it can't be loaded (e.g. offline).
      content = Image.network(
        _sizedUrl(path, width, height, MediaQuery.devicePixelRatioOf(context)),
        fit: BoxFit.cover,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) =>
            frame == null && !wasSynchronouslyLoaded ? placeholder : child,
        errorBuilder: (context, error, stack) => placeholder,
      );
    } else {
      // Picked on this phone and not uploaded yet.
      content = Image.file(
        File(path),
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => placeholder,
      );
    }

    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(width: width, height: height, child: content),
      ),
    );
  }
}

/// A small square copy of the photo when the box is square (Cloudinary
/// crops it); otherwise the photo itself.
String _sizedUrl(String url, double? width, double? height, double ratio) {
  if (width == null || width != height) return url;
  return CloudinaryApi.thumb(url, (width * ratio).ceil());
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.item});

  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = sectionColors(context, item.section);
    return ColoredBox(
      color: background,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = (constraints.biggest.shortestSide * 0.4).clamp(
            18.0,
            48.0,
          );
          return Center(
            child: Icon(
              sectionIcon(item.section),
              size: size,
              color: foreground,
            ),
          );
        },
      ),
    );
  }
}

/// Container and content colours for a menu section.
(Color, Color) sectionColors(BuildContext context, MenuSection section) {
  final app = context.appColors;
  final scheme = context.colors;
  return switch (section) {
    MenuSection.starters => (app.successContainer, app.onSuccessContainer),
    MenuSection.mains => (app.warningContainer, app.onWarningContainer),
    MenuSection.desserts => (app.brassContainer, app.onBrassContainer),
    MenuSection.drinks => (scheme.primaryContainer, scheme.onPrimaryContainer),
  };
}

IconData sectionIcon(MenuSection section) => switch (section) {
  MenuSection.starters => Icons.tapas_outlined,
  MenuSection.mains => Icons.dinner_dining_outlined,
  MenuSection.desserts => Icons.icecream_outlined,
  MenuSection.drinks => Icons.local_drink_outlined,
};
