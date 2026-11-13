import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/venues_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/dish_photo.dart';
import '../../widgets/notifications_bell.dart';
import 'dish_editor_sheet.dart';
import 'my_venue.dart';

/// The venue manager's menu, by section: photos, sold out today, and
/// adding or editing dishes.
class VenueMenuScreen extends StatelessWidget {
  const VenueMenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final venueId = myVenueId(context);
    final venues = context.watch<VenuesProvider>();
    final venue = venues.tryById(venueId);
    final actions = context.read<VenuesProvider>();
    if (venue == null) return const VenueNotLoaded(title: 'Menu');
    // Only the database's copy can be changed (see VenueReadOnlyNote).
    final canEdit = venues.canEdit;
    final noPhoto = venue.menu.where((m) => m.photoPath == null).length;

    Future<void> edit(MenuItem? item) async {
      final result = await showDishEditor(context, initial: item);
      if (result == null || !context.mounted) return;
      if (result.remove && item != null) {
        final index = actions.removeMenuItem(venueId, item.id);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('${item.name} removed.'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () => actions.restoreMenuItem(venueId, item, index),
              ),
            ),
          );
      } else if (result.item != null) {
        if (item == null) {
          actions.addMenuItem(venueId, result.item!);
        } else {
          actions.updateMenuItem(venueId, result.item!);
        }
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Menu'),
        actions: const [NotificationsBell()],
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: () => edit(null),
              icon: const Icon(Icons.add),
              label: const Text('Add dish'),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          96,
        ),
        children: [
          const VenueReadOnlyNote(),
          if (noPhoto > 0)
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: context.appColors.warningContainer,
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.add_a_photo_outlined,
                    color: context.appColors.onWarningContainer,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      '$noPhoto ${noPhoto == 1 ? 'dish has' : 'dishes have'} '
                      'no photo yet. Tap a dish to add one.',
                      style: context.text.bodyMedium?.copyWith(
                        color: context.appColors.onWarningContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Changes apply to outings planned from now on. Orders already '
            'placed keep their price.',
            style: context.text.bodySmall,
          ),
          for (final section in MenuSection.values)
            if (venue.menu.any((m) => m.section == section)) ...[
              const SizedBox(height: AppSpacing.lg),
              Text(section.label.toUpperCase(), style: context.text.labelSmall),
              const SizedBox(height: AppSpacing.sm),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final (i, item)
                        in venue.menu
                            .where((m) => m.section == section)
                            .indexed) ...[
                      if (i > 0) const Divider(),
                      _DishRow(
                        item: item,
                        onTap: canEdit ? () => edit(item) : null,
                        onAvailable: canEdit
                            ? (v) => actions.setAvailable(venueId, item.id, v)
                            : null,
                      ),
                    ],
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }
}

class _DishRow extends StatelessWidget {
  const _DishRow({
    required this.item,
    required this.onTap,
    required this.onAvailable,
  });

  final MenuItem item;

  /// Null while the menu can't be changed (also turns off [onAvailable]).
  final VoidCallback? onTap;
  final ValueChanged<bool>? onAvailable;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.xs,
          AppSpacing.sm,
        ),
        child: Row(
          children: [
            DishPhoto(item: item, width: 56, height: 56),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name, style: context.text.bodyLarge),
                  Row(
                    children: [
                      AmountText(
                        item.price,
                        size: 13,
                        color: context.colors.onSurfaceVariant,
                      ),
                      if (!item.available) ...[
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          'Sold out',
                          style: context.text.bodySmall?.copyWith(
                            color: context.appColors.warning,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      if (item.photoPath == null) ...[
                        const SizedBox(width: AppSpacing.sm),
                        Text('No photo', style: context.text.bodySmall),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            Semantics(
              label: '${item.name} available today',
              child: Switch(value: item.available, onChanged: onAvailable),
            ),
          ],
        ),
      ),
    );
  }
}
