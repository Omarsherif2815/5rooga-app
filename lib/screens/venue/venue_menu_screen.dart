import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/venues_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/dish_photo.dart';
import '../../widgets/notifications_bell.dart';
import 'bookings_screen.dart' show VenueFilterChip;
import 'dish_editor_sheet.dart';
import 'my_venue.dart';

/// The venue manager's menu, by section: photos, sold out today, and
/// adding or editing dishes.
class VenueMenuScreen extends StatefulWidget {
  const VenueMenuScreen({super.key});

  @override
  State<VenueMenuScreen> createState() => _VenueMenuScreenState();
}

class _VenueMenuScreenState extends State<VenueMenuScreen> {
  /// The section chip picked; null shows every section.
  MenuSection? _only;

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
    final soldOut = venue.menu.where((m) => !m.available).length;
    final md = context.matchDay;
    final sections = [
      for (final s in MenuSection.values)
        if (venue.menu.any((m) => m.section == s)) s,
    ];
    final only = sections.contains(_only) ? _only : null;
    final summary = [
      venue.name,
      '${venue.menu.length} ${venue.menu.length == 1 ? 'dish' : 'dishes'}',
      if (soldOut > 0) '$soldOut sold out',
    ].join(' · ');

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
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              backgroundColor: md.amber,
              foregroundColor: MatchDayColors.ink,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              onPressed: () => edit(null),
              icon: const Icon(Icons.add),
              label: Text(
                'Add dish',
                style: context.amountStyle(17, color: MatchDayColors.ink),
              ),
            )
          : null,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        summary.toUpperCase(),
                        semanticsLabel: summary,
                        style: context.overline(),
                      ),
                      const VenueTitle('Menu'),
                    ],
                  ),
                ),
                const NotificationsBell(),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            const VenueReadOnlyNote(),
            if (sections.length > 1)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    VenueFilterChip(
                      label: 'All · ${venue.menu.length}',
                      selected: only == null,
                      onTap: () => setState(() => _only = null),
                    ),
                    for (final s in sections) ...[
                      const SizedBox(width: AppSpacing.sm),
                      VenueFilterChip(
                        label:
                            '${s.label} · '
                            '${venue.menu.where((m) => m.section == s).length}',
                        selected: only == s,
                        onTap: () => setState(() => _only = s),
                      ),
                    ],
                  ],
                ),
              ),
            if (noPhoto > 0) ...[
              const SizedBox(height: AppSpacing.sm),
              VenueBanner(
                tone: VenueTone.warn,
                icon: Icons.add_a_photo_outlined,
                text:
                    '$noPhoto ${noPhoto == 1 ? 'dish has' : 'dishes have'} '
                    'no photo yet. Tap a dish to add one.',
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Changes apply to outings planned from now on. Orders already '
              'placed keep their price.',
              style: context.text.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            for (final section in sections)
              if (only == null || only == section) ...[
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    Expanded(child: VenueOverline(section.label)),
                    ExcludeSemantics(child: VenueOverline('Available today')),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Card(
                  margin: EdgeInsets.zero,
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
    final md = context.matchDay;
    final facts = [
      item.price.format(),
      if (!item.available) 'Sold out today',
      if (item.available) ...item.tags.map((t) => t.label),
      if (item.photoPath == null) 'No photo',
    ].join(' · ');

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 8, 8),
          child: Row(
            children: [
              Opacity(
                opacity: item.available ? 1 : .6,
                child: DishPhoto(item: item, width: 46, height: 46, radius: 10),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name.toUpperCase(),
                      semanticsLabel: item.name,
                      style: context.amountStyle(17).copyWith(height: 1.05),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      facts.toUpperCase(),
                      semanticsLabel: facts,
                      style: context.amountStyle(
                        13,
                        weight: FontWeight.w500,
                        color: item.available
                            ? context.colors.onSurfaceVariant
                            : md.warn,
                      ),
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
      ),
    );
  }
}
