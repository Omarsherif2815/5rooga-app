import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/hours.dart';
import '../../logic/money.dart';
import '../../models/models.dart';
import '../../providers/venues_provider.dart';
import '../../router.dart';
import '../../theme/app_theme.dart';
import '../../widgets/flip_digits.dart';
import '../../widgets/scoreboard_panel.dart';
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

/// The average dish on [venue]'s menu in whole pounds, or null without a
/// menu.
Money? averageDish(Venue venue) {
  if (venue.menu.isEmpty) return null;
  final total = venue.menu.fold(0, (sum, m) => sum + m.price.piastres);
  return Money.egp((total / venue.menu.length / 100).round());
}

/// "18:00" as "6 PM", "18:30" as "6:30 PM".
String shortTime(String hhmm) => timeLabel(hhmm).replaceAll(':00', '');

/// Whether [venue] is open at [now], in a few words: "Open · till 2 AM",
/// "Closed · opens 2 PM", "Closed · 2 PM tmrw" or "Closed". Null when the
/// venue hasn't set its hours.
String? openLine(Venue venue, DateTime now) {
  final hours = venue.hours;
  if (hours == null || hours.isEmpty) return null;
  final minutes = now.hour * 60 + now.minute;
  final today = hours[dayKey(now)];

  if (venue.isOpen(now)) {
    // Today's hours if they started already, else last night's late hours.
    final startedToday = today != null && minutes >= minutesOf(today.open);
    final close = startedToday
        ? today.close
        : hours[dayKey(now.subtract(const Duration(days: 1)))]?.close;
    return close == null ? 'Open now' : 'Open · till ${shortTime(close)}';
  }
  if (today != null && minutes < minutesOf(today.open)) {
    return 'Closed · opens ${shortTime(today.open)}';
  }
  final tomorrow = hours[dayKey(now.add(const Duration(days: 1)))];
  return tomorrow == null
      ? 'Closed'
      : 'Closed · ${shortTime(tomorrow.open)} tmrw';
}

/// Explore, the "league table": the places you can go to, with search,
/// type tiles, price chips and "Near me". Tap a place for its details and
/// menu ([Routes.venue]). Pull down to load them again.
///
/// "Near me" asks for the phone's location (only when tapped), then lists
/// the nearest places first with their distance. If location is off or
/// denied, a note says so and the order stays as it was.
///
/// While the first load runs it shows a spinner; when it fails with nothing
/// to show, an error with Retry; when the places shown are an older copy
/// (offline), a note under them with Retry.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final _search = TextEditingController();
  final _kinds = <VenueKind>{};
  final _prices = <int>{};

  /// "Near me" was tapped but the location is off or denied.
  var _locationOff = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _query => _search.text.trim();

  bool get _filtering =>
      _query.isNotEmpty || _kinds.isNotEmpty || _prices.isNotEmpty;

  bool _matches(Venue v) {
    final q = _query.toLowerCase();
    final textOk =
        q.isEmpty ||
        v.name.toLowerCase().contains(q) ||
        v.area.toLowerCase().contains(q) ||
        v.kind.label.toLowerCase().contains(q);
    return textOk &&
        (_kinds.isEmpty || _kinds.contains(v.kind)) &&
        (_prices.isEmpty || _prices.contains(v.priceLevel));
  }

  /// The filters in a few words for the board's header, e.g.
  /// "Bowling · Budget · “sushi”", or null with no filter on.
  String? get _filterLabel {
    final parts = [
      if (_kinds.isNotEmpty) [for (final k in _kinds) k.label].join(' + '),
      if (_prices.isNotEmpty)
        [for (final p in _prices) priceLabels[p]].join(' + '),
      if (_query.isNotEmpty) '“$_query”',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// "No bowling places match “sushi”".
  String get _noMatchTitle {
    final kind = _kinds.length == 1
        ? '${_kinds.first.label.toLowerCase()} '
        : '';
    final query = _query.isEmpty ? '' : ' “$_query”';
    return 'No ${kind}places match$query';
  }

  Future<void> _toggleNearMe(VenuesProvider provider, bool on) async {
    if (!on) {
      setState(() => _locationOff = false);
      provider.sortByName();
      return;
    }
    // Read the venues again too: a manager may have moved their venue.
    final (found, _) = await (provider.locate(), provider.load()).wait;
    if (!mounted) return;
    setState(() => _locationOff = !found);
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
    final offline = error && provider.loadError!.startsWith('Offline.');
    // Nothing to show yet: the first load is still running (or about to).
    final firstLoad =
        all.isEmpty &&
        provider.loadError == null &&
        (provider.loading || !provider.loaded);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: 20,
        title: Text(
          'EXPLORE',
          semanticsLabel: 'Explore',
          style: context.amountStyle(38).copyWith(height: 1),
        ),
        actions: [
          if (offline && all.isNotEmpty) const _OfflineTag(),
          const SizedBox(width: 12),
        ],
      ),
      body: RefreshIndicator(
        // Pull to refresh also finds the phone again while Near me is on,
        // so the distances follow you when you move.
        onRefresh: () async {
          await provider.load();
          if (provider.nearMeFirst) await provider.locate();
        },
        child: ListView(
          // Pull to refresh works even when the list is short.
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 24),
          children: [
            _SearchField(controller: _search, onChanged: () => setState(() {})),
            const SizedBox(height: 12),
            _TileRow(
              children: [
                if (provider.canLocate)
                  CategoryTile(
                    icon: Icons.near_me_outlined,
                    label: 'Near me',
                    tooltip: 'Show the nearest places first',
                    busy: provider.locating,
                    selected: provider.nearMeFirst,
                    onTap: provider.locating
                        ? null
                        : () => _toggleNearMe(provider, !provider.nearMeFirst),
                  ),
                for (final kind in VenueKind.values)
                  CategoryTile(
                    icon: venueIcon(kind),
                    label: kind.label,
                    selected: _kinds.contains(kind),
                    onTap: () => setState(() {
                      _kinds.contains(kind)
                          ? _kinds.remove(kind)
                          : _kinds.add(kind);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _TileRow(
              children: [
                for (final MapEntry(key: level, value: label)
                    in priceLabels.entries)
                  _PriceChip(
                    label: label,
                    tooltip: _priceHints[level]!,
                    selected: _prices.contains(level),
                    onSelected: (on) => setState(() {
                      on ? _prices.add(level) : _prices.remove(level);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_locationOff) ...[
              _Banner(
                tone: _Tone.warn,
                icon: Icons.location_off_outlined,
                text: 'Location is off, so we can’t sort by distance.',
                action: OutlinedButton(
                  style: _smallButton,
                  onPressed: provider.locating
                      ? null
                      : () => _toggleNearMe(provider, true),
                  child: const Text('Allow location'),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (firstLoad)
              const _Loading()
            else if (all.isEmpty && error)
              _Banner(
                tone: _Tone.error,
                icon: Icons.error_outline,
                text: "Couldn't load places. Check your connection.",
                action: OutlinedButton.icon(
                  style: _smallButton,
                  onPressed: provider.load,
                  icon: const Icon(Icons.refresh, size: 20),
                  label: const Text('Retry'),
                ),
              )
            else if (all.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No places yet. Pull down to check again.',
                  textAlign: TextAlign.center,
                  style: context.text.bodyLarge?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              )
            else ...[
              if (venues.isEmpty)
                _NoMatch(
                  label: _filterLabel ?? 'Places',
                  title: _noMatchTitle,
                  onClear: _filtering ? _clearFilters : null,
                )
              else ...[
                ScoreboardPanel(
                  label:
                      _filterLabel ??
                      (offline
                          ? 'Saved places'
                          : provider.nearMeFirst
                          ? 'Nearest to you'
                          : 'All places'),
                  value: offline
                      ? 'Offline'
                      : '${venues.length} '
                            '${venues.length == 1 ? 'place' : 'places'}',
                  children: [
                    for (final (i, venue) in venues.indexed)
                      _VenueRow(
                        rank: i + 1,
                        venue: venue,
                        km: provider.distanceKm(venue),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${venues.length} ${venues.length == 1 ? 'place' : 'places'}'
                  ' your group can book through 5rooga.',
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                Text(
                  'Prices are the average dish on the menu.',
                  style: context.text.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
              if (error) ...[
                const SizedBox(height: 12),
                _Banner(
                  tone: _Tone.neutral,
                  icon: Icons.history,
                  // "Offline. Showing places saved 12:40" when the places
                  // came from the cache; any other failure says so plainly.
                  text: offline
                      ? provider.loadError!
                      : "Couldn't refresh the places. Check your connection.",
                  detail:
                      'Hours and distances may be out of date. Booking '
                      'needs a connection; you can still browse.',
                  action: TextButton(
                    style: _smallButton,
                    onPressed: provider.load,
                    child: const Text('Retry'),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// The small 48 dp buttons inside banners and the no-match board.
final _smallButton = ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
  padding: const WidgetStatePropertyAll(
    EdgeInsetsDirectional.symmetric(horizontal: 16),
  ),
);

/// The search box: a bordered field with a clear button once something is
/// typed.
class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typing = controller.text.isNotEmpty;
    return SearchBar(
      controller: controller,
      hintText: 'Search places or areas',
      leading: Icon(Icons.search, color: colors.onSurfaceVariant),
      trailing: [
        if (typing)
          IconButton(
            tooltip: 'Clear search',
            icon: const Icon(Icons.close),
            onPressed: () {
              controller.clear();
              onChanged();
            },
          ),
      ],
      elevation: const WidgetStatePropertyAll(0),
      constraints: const BoxConstraints(minHeight: 52),
      backgroundColor: WidgetStatePropertyAll(colors.surfaceContainerLowest),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      side: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.focused)
            ? BorderSide(color: colors.primary, width: 2)
            : BorderSide(color: colors.outline, width: 1.5),
      ),
      textStyle: WidgetStatePropertyAll(context.text.bodyLarge),
      onChanged: (_) => onChanged(),
    );
  }
}

/// One horizontally scrolling row of tiles or chips.
class _TileRow extends StatelessWidget {
  const _TileRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            child,
          ],
        ],
      ),
    );
  }
}

/// An 80 dp square category tile ("Near me", "Padel court"...): icon at
/// the top, the word in caps at the bottom. Selected tiles are navy with
/// amber text.
class CategoryTile extends StatelessWidget {
  const CategoryTile({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.busy = false,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  /// Shows a small spinner instead of the icon (e.g. while locating).
  final bool busy;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final colors = context.colors;
    final fg = selected ? md.amber : colors.onSurface;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(
        color: selected ? md.scoreboard : colors.outlineVariant,
        width: 1.5,
      ),
    );
    final tile = Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? md.scoreboard : colors.surfaceContainerLowest,
        shape: shape,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: Container(
            constraints: const BoxConstraints(minWidth: 80),
            height: 80,
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (busy)
                  SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                  )
                else
                  Icon(icon, color: fg),
                Text(
                  label.toUpperCase(),
                  semanticsLabel: label,
                  style: context
                      .amountStyle(15, color: fg)
                      .copyWith(letterSpacing: .9),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final tooltip = this.tooltip;
    return tooltip == null ? tile : Tooltip(message: tooltip, child: tile);
  }
}

/// A price filter chip ("BUDGET"): 40 dp, radius 10, navy with amber text
/// when selected.
class _PriceChip extends StatelessWidget {
  const _PriceChip({
    required this.label,
    required this.tooltip,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final String tooltip;
  final bool selected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final colors = context.colors;
    return FilterChip(
      label: Text(label.toUpperCase(), semanticsLabel: label),
      tooltip: tooltip,
      selected: selected,
      onSelected: onSelected,
      showCheckmark: false,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      side: BorderSide(
        color: selected ? md.scoreboard : colors.outlineVariant,
        width: 1.5,
      ),
      backgroundColor: colors.surfaceContainerLowest,
      selectedColor: md.scoreboard,
      labelStyle: context
          .amountStyle(
            14,
            weight: FontWeight.w600,
            color: selected ? md.amber : colors.onSurface,
          )
          .copyWith(letterSpacing: .84),
    );
  }
}

/// The colour families of a [_Banner] (the design's k-wa, k-er, k-mu).
enum _Tone { warn, error, neutral }

/// A tinted note with an icon, text and an optional button under it.
class _Banner extends StatelessWidget {
  const _Banner({
    required this.tone,
    required this.icon,
    required this.text,
    this.detail,
    this.action,
  });

  final _Tone tone;
  final IconData icon;
  final String text;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final (background, accent) = switch (tone) {
      _Tone.warn => (md.warnTint, md.warn),
      _Tone.error => (md.errTint, md.err),
      _Tone.neutral => (md.fill, md.muted),
    };
    final detail = this.detail;
    final action = this.action;
    return Semantics(
      liveRegion: tone == _Tone.error,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: accent),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text, style: context.text.bodyLarge),
                  if (detail != null)
                    Text(
                      detail,
                      style: context.text.bodyMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  if (action != null) ...[const SizedBox(height: 8), action],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The board when the filters leave nothing: "0 results" on flip tiles,
/// what didn't match, and Clear filters.
class _NoMatch extends StatelessWidget {
  const _NoMatch({required this.label, required this.title, this.onClear});

  final String label;
  final String title;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final onClear = this.onClear;
    return ScoreboardPanel(
      label: label,
      value: '0 results',
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FlipDigits('00', semanticsLabel: 'No results'),
              const SizedBox(height: 10),
              Text(
                title,
                style: context.text.titleMedium?.copyWith(
                  color: md.onScoreboard,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Try another word or clear the filters.',
                style: context.text.bodyMedium?.copyWith(
                  color: md.scoreboardMuted,
                ),
              ),
              if (onClear != null) ...[
                const SizedBox(height: 10),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: md.amber,
                    foregroundColor: MatchDayColors.ink,
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: onClear,
                  child: const Text('Clear filters'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            'Loading places…',
            style: context.text.bodyLarge?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// "OFFLINE" next to the title while the places come from the saved copy.
class _OfflineTag extends StatelessWidget {
  const _OfflineTag();

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return Container(
      height: 26,
      padding: const EdgeInsetsDirectional.fromSTEB(6, 0, 9, 0),
      decoration: BoxDecoration(
        color: md.fill,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_off_outlined, size: 16, color: md.muted),
          const SizedBox(width: 4),
          Text(
            'OFFLINE',
            semanticsLabel: 'Offline',
            style: context
                .amountStyle(13, weight: FontWeight.w600, color: md.muted)
                .copyWith(letterSpacing: .8),
          ),
        ],
      ),
    );
  }
}

/// One place on the board: rank, name in caps, what it is and how booking
/// works, and on the end side the distance and whether it's open.
class _VenueRow extends StatelessWidget {
  const _VenueRow({required this.rank, required this.venue, this.km});

  /// Fixed colours for open / closed on the navy board (the design's
  /// .open and .closed), always with the word.
  static const _openColor = Color(0xFF7FD3A3);
  static const _closedColor = Color(0xFFF2A094);

  final int rank;
  final Venue venue;

  /// How far it is from the phone, once "Near me" found the position.
  final double? km;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final km = this.km;
    final average = averageDish(venue);
    final open = openLine(venue, DateTime.now());
    final small = context.text.bodySmall?.copyWith(
      color: md.scoreboardMuted,
      fontWeight: FontWeight.w500,
      fontSize: 12,
    );
    final facts = [
      if (venue.needsPreorder) 'Order ahead',
      venue.policyLabel,
      if (average != null) '≈ ${average.format()}',
    ].join(' · ');

    return MergeSemantics(
      child: InkWell(
        // The place's details and menu.
        onTap: () =>
            Navigator.pushNamed(context, Routes.venue, arguments: venue.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 22,
                child: Text(
                  '$rank',
                  style: context.amountStyle(18, color: md.scoreboardMuted),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      venue.name.toUpperCase(),
                      semanticsLabel: venue.name,
                      style: context
                          .amountStyle(19, color: md.onScoreboard)
                          .copyWith(height: 1.05),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${venue.kind.label} · ${venue.area}'
                      ' · ${priceLabels[venue.priceLevel]}',
                      style: small,
                    ),
                    Text(facts, style: small),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (km != null)
                    Text(
                      formatKm(km).toUpperCase(),
                      semanticsLabel: '${formatKm(km)} away',
                      style: context.amountStyle(
                        17,
                        weight: FontWeight.w600,
                        color: md.onScoreboard,
                      ),
                    ),
                  if (open != null)
                    Text(
                      open.toUpperCase(),
                      semanticsLabel: open,
                      style: context
                          .amountStyle(
                            12,
                            weight: FontWeight.w600,
                            color: open.startsWith('Open')
                                ? _openColor
                                : _closedColor,
                          )
                          .copyWith(letterSpacing: 1.2),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
