import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models.dart';
import '../../data/venues_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/venue_icon.dart';

/// Explore: the places you can go to, with search and type filters, and a
/// quick way to plan an outing.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  var _query = '';
  final _kinds = <VenueKind>{};

  bool _matches(Venue v) {
    final q = _query.trim().toLowerCase();
    final textOk =
        q.isEmpty ||
        v.name.toLowerCase().contains(q) ||
        v.area.toLowerCase().contains(q) ||
        v.kind.label.toLowerCase().contains(q);
    return textOk && (_kinds.isEmpty || _kinds.contains(v.kind));
  }

  @override
  Widget build(BuildContext context) {
    final venues = ref.watch(venuesProvider).where(_matches).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Explore')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          SearchBar(
            hintText: 'Search places or areas',
            leading: const Icon(Icons.search),
            elevation: const WidgetStatePropertyAll(0),
            onChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: AppSpacing.md),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final kind in VenueKind.values) ...[
                  FilterChip(
                    avatar: Icon(venueIcon(kind), size: 18),
                    label: Text(kind.label),
                    selected: _kinds.contains(kind),
                    onSelected: (on) => setState(() {
                      on ? _kinds.add(kind) : _kinds.remove(kind);
                    }),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            venues.isEmpty
                ? 'No places match. Try another word or clear the filters.'
                : '${venues.length} ${venues.length == 1 ? 'place' : 'places'}'
                      ' your group can book through 5rooga.',
            style: context.text.bodySmall,
          ),
          for (final venue in venues) ...[
            const SizedBox(height: AppSpacing.cardGap),
            _VenueCard(venue: venue),
          ],
        ],
      ),
    );
  }
}

class _VenueCard extends StatelessWidget {
  const _VenueCard({required this.venue});

  final Venue venue;

  @override
  Widget build(BuildContext context) {
    final cheapest = venue.menu.isEmpty
        ? null
        : venue.menu
              .map((m) => m.price)
              .reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
    final facts = [
      if (venue.needsPreorder) 'Order ahead in the app',
      venue.needsDeposit
          ? 'Deposit ${venue.deposit.format()} per person'
          : 'No deposit',
      if (cheapest != null) 'Menu from ${cheapest.format()}',
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: context.colors.surfaceContainer,
                  foregroundColor: context.colors.onSurfaceVariant,
                  child: Icon(venueIcon(venue.kind)),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(venue.name, style: context.text.titleMedium),
                      Text(
                        '${venue.kind.label} · ${venue.area}',
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final fact in facts)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  children: [
                    Icon(
                      Icons.check,
                      size: 16,
                      color: context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: Text(fact, style: context.text.bodyMedium)),
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.md),
            FilledButton.tonal(
              onPressed: () => context.push(
                Uri(
                  path: Routes.newOuting,
                  queryParameters: {'place': venue.id},
                ).toString(),
              ),
              child: Text(
                'Plan an outing here',
                semanticsLabel: 'Plan an outing at ${venue.name}',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
