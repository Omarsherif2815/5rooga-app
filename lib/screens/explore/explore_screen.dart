import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/venues_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/venue_icon.dart';

/// The words for [Venue.priceLevel] 1, 2 and 3, shown on the price filter
/// and on each place.
const priceLabels = {1: 'Budget', 2: 'Mid', 3: 'Treat'};

/// What each price word means, as the filter chips' tooltips. A place
/// with a menu is ranked by its average dish; one without a menu by its
/// deposit per person ([Venue.priceLevel]).
const _priceHints = {
  1: 'Average dish, or deposit, under 100 EGP',
  2: 'Average dish, or deposit, 100 to 199 EGP',
  3: 'Average dish, or deposit, 200 EGP or more',
};

/// A distance as shown on a place, e.g. "1.2 km".
String formatKm(double km) => '${km.toStringAsFixed(1)} km';

/// Explore: the places you can go to, with search, type and price filters,
/// and a quick way to plan an outing. Tap a place for its details and menu
/// ([Routes.venue]). Pull down to load them again.
///
/// "Near me" asks for the phone's location (only when tapped), then lists
/// the nearest places first with their distance. If location is off or
/// denied, a SnackBar says so and the order stays as it was.
///
/// While the first load runs it shows a spinner; when it fails with nothing
/// to show, an error with Retry; when the places shown are an older copy
/// (offline), a note above them with Retry.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final _search = TextEditingController();
  final _kinds = <VenueKind>{};
  final _prices = <int>{};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool get _filtering =>
      _search.text.trim().isNotEmpty || _kinds.isNotEmpty || _prices.isNotEmpty;

  bool _matches(Venue v) {
    final q = _search.text.trim().toLowerCase();
    final textOk =
        q.isEmpty ||
        v.name.toLowerCase().contains(q) ||
        v.area.toLowerCase().contains(q) ||
        v.kind.label.toLowerCase().contains(q);
    return textOk &&
        (_kinds.isEmpty || _kinds.contains(v.kind)) &&
        (_prices.isEmpty || _prices.contains(v.priceLevel));
  }

  Future<void> _toggleNearMe(VenuesProvider provider, bool on) async {
    if (!on) {
      provider.sortByName();
      return;
    }
    final found = await provider.locate();
    if (found || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Turn on location to sort by distance')),
      );
  }

  void _clearFilters() => setState(() {
    _search.clear();
    _kinds.clear();
    _prices.clear();
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<VenuesProvider>();
    final all = provider.venues;
    final venues = provider.listed.where(_matches).toList();
    final error = provider.loadError != null && !provider.loading;
    // Nothing to show yet: the first load is still running (or about to).
    final firstLoad =
        all.isEmpty &&
        provider.loadError == null &&
        (provider.loading || !provider.loaded);

    return Scaffold(
      appBar: AppBar(title: const Text('Explore')),
      body: RefreshIndicator(
        onRefresh: provider.load,
        child: ListView(
          // Pull to refresh works even when the list is short.
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.sm,
            AppSpacing.screen,
            AppSpacing.xl,
          ),
          children: [
            SearchBar(
              controller: _search,
              hintText: 'Search places or areas',
              leading: const Icon(Icons.search),
              elevation: const WidgetStatePropertyAll(0),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: AppSpacing.md),
            _ChipRow(
              children: [
                for (final kind in VenueKind.values)
                  FilterChip(
                    avatar: Icon(venueIcon(kind), size: 18),
                    label: Text(kind.label),
                    selected: _kinds.contains(kind),
                    onSelected: (on) => setState(() {
                      on ? _kinds.add(kind) : _kinds.remove(kind);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            _ChipRow(
              children: [
                if (provider.canLocate)
                  FilterChip(
                    avatar: provider.locating
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.near_me_outlined, size: 18),
                    label: const Text('Near me'),
                    tooltip: 'Show the nearest places first',
                    selected: provider.nearMeFirst,
                    onSelected: provider.locating
                        ? null
                        : (on) => _toggleNearMe(provider, on),
                  ),
                for (final MapEntry(key: level, value: label)
                    in priceLabels.entries)
                  FilterChip(
                    label: Text(label),
                    tooltip: _priceHints[level],
                    selected: _prices.contains(level),
                    onSelected: (on) => setState(() {
                      on ? _prices.add(level) : _prices.remove(level);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            if (firstLoad)
              const _Message(busy: true, text: 'Loading places…')
            else if (all.isEmpty && error)
              _Message(
                text: "Couldn't load places. Check your connection.",
                action: FilledButton.tonal(
                  onPressed: provider.load,
                  child: const Text('Retry'),
                ),
              )
            else if (all.isEmpty)
              const _Message(text: 'No places yet. Pull down to check again.')
            else ...[
              if (error)
                _OfflineNote(
                  // "Offline. Showing places saved 12:40" when the places
                  // came from the cache; any other failure says so plainly.
                  text: provider.loadError!.startsWith('Offline.')
                      ? provider.loadError!
                      : "Couldn't refresh the places. Check your connection.",
                  onRetry: provider.load,
                ),
              if (venues.isEmpty)
                _Message(
                  text:
                      'No places match. Try another word or clear the '
                      'filters.',
                  action: _filtering
                      ? TextButton(
                          onPressed: _clearFilters,
                          child: const Text('Clear filters'),
                        )
                      : null,
                )
              else
                Text(
                  '${venues.length} ${venues.length == 1 ? 'place' : 'places'}'
                  ' your group can book through 5rooga.',
                  style: context.text.bodySmall,
                ),
              for (final venue in venues) ...[
                const SizedBox(height: AppSpacing.cardGap),
                _VenueCard(venue: venue, km: provider.distanceKm(venue)),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// One horizontally scrolling row of filter chips.
class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final chip in children) ...[
            chip,
            const SizedBox(width: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}

/// A centred message under the filters: loading, empty or failed, with an
/// optional button.
class _Message extends StatelessWidget {
  const _Message({required this.text, this.busy = false, this.action});

  final String text;
  final bool busy;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Column(
        children: [
          if (busy) ...[
            const CircularProgressIndicator(),
            const SizedBox(height: AppSpacing.lg),
          ],
          Text(
            text,
            textAlign: TextAlign.center,
            style: context.text.bodyLarge?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: AppSpacing.md),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Above the places when they couldn't be refreshed, so an older copy is
/// on screen: says so, with Retry.
class _OfflineNote extends StatelessWidget {
  const _OfflineNote({required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Card(
        color: colors.warningContainer,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.sm,
            AppSpacing.sm,
          ),
          child: Row(
            children: [
              Icon(Icons.cloud_off_outlined, color: colors.onWarningContainer),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  text,
                  style: context.text.bodyMedium?.copyWith(
                    color: colors.onWarningContainer,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: colors.onWarningContainer,
                  minimumSize: const Size(
                    AppSizes.minTouchTarget,
                    AppSizes.minTouchTarget,
                  ),
                ),
                onPressed: onRetry,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VenueCard extends StatelessWidget {
  const _VenueCard({required this.venue, this.km});

  final Venue venue;

  /// How far it is from the phone, once "Near me" found the position.
  final double? km;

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
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        // The place's details and menu.
        onTap: () =>
            Navigator.pushNamed(context, Routes.venue, arguments: venue.id),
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
                          '${venue.kind.label} · ${venue.area}'
                          ' · ${priceLabels[venue.priceLevel]}'
                          '${km == null ? '' : ' · ${formatKm(km!)}'}',
                          style: context.text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    color: context.colors.onSurfaceVariant,
                    semanticLabel: 'Open details',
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
                      Expanded(
                        child: Text(fact, style: context.text.bodyMedium),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: AppSpacing.md),
              FilledButton.tonal(
                onPressed: () => Navigator.pushNamed(
                  context,
                  Routes.newOuting,
                  arguments: venue.id,
                ),
                child: Text(
                  'Plan an outing here',
                  semanticsLabel: 'Plan an outing at ${venue.name}',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
