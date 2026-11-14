import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/dates.dart';
import '../../logic/hours.dart';
import '../../models/models.dart';
import '../../providers/venues_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/dish_photo.dart';
import '../../widgets/venue_icon.dart';
import 'explore_screen.dart';

/// One place in detail: what it is, how far it is, its booking rules and
/// its menu by section, with "Plan an outing here" at the bottom.
///
/// The venue id comes as the route's arguments (String). An id that isn't
/// among the venues shows a "not found" message; while the first load is
/// still running it shows a spinner instead.
class VenueScreen extends StatelessWidget {
  const VenueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final id = ModalRoute.of(context)?.settings.arguments as String?;
    final provider = context.watch<VenuesProvider>();
    final venue = id == null ? null : provider.tryById(id);

    if (venue == null) {
      final firstLoad =
          provider.loadError == null && (provider.loading || !provider.loaded);
      return Scaffold(
        appBar: AppBar(title: const Text('Place')),
        body: firstLoad ? const _Loading() : const _NotFound(),
      );
    }

    final km = provider.distanceKm(venue);
    final sections = [
      for (final s in MenuSection.values)
        if (venue.menu.any((m) => m.section == s)) s,
    ];

    return Scaffold(
      appBar: AppBar(title: Text(venue.name)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          _InfoCard(venue: venue, km: km),
          const SizedBox(height: AppSpacing.cardGap),
          _RulesCard(venue: venue),
          if (venue.hours != null) ...[
            const SizedBox(height: AppSpacing.cardGap),
            _HoursCard(venue: venue),
          ],
          const SizedBox(height: AppSpacing.xl),
          Text('Menu', style: context.text.titleLarge),
          if (sections.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                'This place has no menu in the app.',
                style: context.text.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
          for (final s in sections) ...[
            Padding(
              padding: const EdgeInsets.only(
                top: AppSpacing.lg,
                bottom: AppSpacing.xs,
              ),
              child: Semantics(
                header: true,
                child: Text(s.label, style: context.text.titleMedium),
              ),
            ),
            for (final item in venue.menu.where((m) => m.section == s))
              _DishRow(item: item),
          ],
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: context.colors.surface,
          border: Border(top: BorderSide(color: context.colors.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
              ),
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
          ),
        ),
      ),
    );
  }
}

/// What the place is, where, how pricey, and how far (once known).
class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.venue, this.km});

  final Venue venue;
  final double? km;

  @override
  Widget build(BuildContext context) {
    final photo = venue.photoUrl;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (photo != null && photo.startsWith('https://'))
            ExcludeSemantics(
              child: Image.network(
                photo,
                height: 160,
                fit: BoxFit.cover,
                // No cover photo when it can't be loaded (e.g. offline).
                errorBuilder: (context, error, stack) =>
                    const SizedBox.shrink(),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: context.colors.surfaceContainer,
                  foregroundColor: context.colors.onSurfaceVariant,
                  child: Icon(venueIcon(venue.kind)),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(venue.name, style: context.text.headlineSmall),
                      Text(
                        '${venue.kind.label} · ${venue.area}'
                        ' · ${priceLabels[venue.priceLevel]}',
                        style: context.text.bodyMedium?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                      if (km != null)
                        Text(
                          '${formatKm(km!)} away',
                          style: context.text.bodyMedium?.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The working hours for each day, and whether the place is open now.
class _HoursCard extends StatelessWidget {
  const _HoursCard({required this.venue});

  final Venue venue;

  @override
  Widget build(BuildContext context) {
    final open = venue.isOpen(DateTime.now());
    final secondary = context.text.bodyMedium?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Working hours', style: context.text.titleMedium),
                ),
                Text(
                  open ? 'Open now' : 'Closed',
                  style: context.text.labelLarge?.copyWith(
                    color: open
                        ? context.appColors.success
                        : context.appColors.warning,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final (i, day) in weekdayKeys.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  children: [
                    Expanded(child: Text(Dates.weekdays[i], style: secondary)),
                    Text(
                      venue.hours![day]?.label ?? 'Closed',
                      style: context.text.bodyMedium,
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

/// How booking works at this place: ordering ahead, the deposit, prices.
class _RulesCard extends StatelessWidget {
  const _RulesCard({required this.venue});

  final Venue venue;

  @override
  Widget build(BuildContext context) {
    final prices = [for (final m in venue.menu) m.price]
      ..sort((a, b) => a.compareTo(b));
    final rules = <(IconData, String)>[
      venue.needsPreorder
          ? (Icons.receipt_long_outlined, 'Everyone orders ahead in the app')
          : (Icons.storefront_outlined, 'Order when you get there'),
      (
        Icons.account_balance_wallet_outlined,
        venue.needsDeposit
            ? 'Deposit ${venue.deposit.format()} per person to book'
            : venue.paysInFull
            ? 'Pay in full before: everyone pays their pre-order share'
            : 'Pay at the venue',
      ),
      if (prices.isNotEmpty)
        (
          Icons.restaurant_menu_outlined,
          prices.first == prices.last
              ? 'Menu ${prices.first.format()}'
              : 'Menu from ${prices.first.format()} to ${prices.last.format()}',
        ),
      (Icons.percent, 'Bills add 12% service and 14% VAT'),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'How booking works'.toUpperCase(),
              style: context.text.labelSmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final (icon, text) in rules)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  children: [
                    Icon(
                      icon,
                      size: 20,
                      color: context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: Text(text, style: context.text.bodyMedium)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One dish on the menu (to look at; ordering happens in an outing).
class _DishRow extends StatelessWidget {
  const _DishRow({required this.item});

  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    final details = [for (final t in item.tags) t.label].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DishPhoto(item: item, width: 72, height: 72),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name, style: context.text.bodyLarge),
                  if (item.description.isNotEmpty)
                    Text(
                      item.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall,
                    ),
                  if (details.isNotEmpty)
                    Text(
                      details,
                      style: context.text.bodySmall?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      AmountText(item.price),
                      const Spacer(),
                      if (!item.available)
                        Text(
                          'Sold out today',
                          style: context.text.bodySmall?.copyWith(
                            color: context.appColors.warning,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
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

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Loading the place…',
            style: context.text.bodyLarge?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// The id isn't among the venues (removed, or a wrong link).
class _NotFound extends StatelessWidget {
  const _NotFound();

  void _back(BuildContext context) {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacementNamed(Routes.explore);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.wrong_location_outlined,
              size: 48,
              color: context.colors.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              "We couldn't find this place",
              textAlign: TextAlign.center,
              style: context.text.titleMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'It may have been removed. Pick another place in Explore.',
              textAlign: TextAlign.center,
              style: context.text.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.tonal(
              onPressed: () => _back(context),
              child: const Text('Back to Explore'),
            ),
          ],
        ),
      ),
    );
  }
}
