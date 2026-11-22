import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'dashed_line.dart';

/// Which venue a [VenueScene] draws.
enum SceneKind { cafe, restaurant, padel, bowling, escapeRoom }

/// The small badge on a seat: done (check), waiting (clock) or birthday
/// (cake). What "done" means (ordered, paid...) depends on the screen.
enum SeatBadge {
  done('done'),
  waiting('waiting'),
  birthday('birthday');

  const SeatBadge(this.label);

  /// Read out by screen readers.
  final String label;
}

/// One person in a [VenueScene].
class SceneSeat {
  const SceneSeat({
    required this.name,
    required this.colorIndex,
    this.badge,
    this.isHead = false,
  });

  /// "You", "Sara"... The first letter is the avatar's initial.
  final String name;

  /// Person colour index (You, Sara, Omar, Ali, Mariam, then extras).
  final int colorIndex;
  final SeatBadge? badge;

  /// The head of the table (the birthday person): an amber ring, and at a
  /// restaurant the seat at the end of the table.
  final bool isHead;

  String get initial =>
      name.isEmpty ? '?' : name.characters.first.toUpperCase();
}

/// The line-up drawn as the venue, the design's third signature.
///
/// - café: round tables of up to 4 seats;
/// - restaurant: one dining table, seats on both sides and the head at the
///   end;
/// - padel: a court of 4, a bench for 5–7, a court per 4 for 8+;
/// - bowling: lanes of up to 6, the number under each avatar is the turn;
/// - escape room: rooms of up to 6.
///
/// Group rules: up to 8 people get full avatars with names; 9–16 get small
/// avatars with the initial (the name shows on tap); over 16 the group is
/// split into units (Table A, Court 2...) with a pager.
class VenueScene extends StatefulWidget {
  const VenueScene({
    super.key,
    required this.kind,
    required this.seats,
    this.caption,
    this.captionEnd,
    this.centerLabel,
    this.firstNumber = 1,
  });

  final SceneKind kind;
  final List<SceneSeat> seats;

  /// Top-start caption, e.g. "Table T7 · terrace".
  final String? caption;

  /// Top-end caption, e.g. "9 / 12 ordered".
  final String? captionEnd;

  /// Written on a single café table, e.g. "3 / 4".
  final String? centerLabel;

  /// Number of the first lane (bowling), e.g. 7 for "Lane 7".
  final int firstNumber;

  @override
  State<VenueScene> createState() => _VenueSceneState();
}

/// One page of a scene: its units (tables, courts, lanes, rooms) and, for
/// padel, the people on the bench.
class _Page {
  const _Page(
    this.units, {
    this.bench = const [],
    this.caption,
    this.first = 0,
  });

  final List<List<SceneSeat>> units;
  final List<SceneSeat> bench;
  final String? caption;

  /// Index of the first unit (for lane numbers and room letters).
  final int first;

  int get count => units.fold(0, (sum, u) => sum + u.length) + bench.length;
}

class _VenueSceneState extends State<VenueScene> {
  int _page = 0;

  /// Splits [seats] into [parts] groups whose sizes differ by at most one.
  static List<List<SceneSeat>> _balanced(List<SceneSeat> seats, int parts) {
    final groups = <List<SceneSeat>>[];
    var start = 0;
    for (var i = 0; i < parts; i++) {
      final size = (seats.length - start) ~/ (parts - i);
      groups.add(seats.sublist(start, start + size));
      start += size;
    }
    return groups;
  }

  static List<List<SceneSeat>> _chunks(List<SceneSeat> seats, int size) => [
    for (var i = 0; i < seats.length; i += size)
      seats.sublist(i, math.min(i + size, seats.length)),
  ];

  static String _letter(int i) => String.fromCharCode(65 + i);

  List<_Page> _pages() {
    final seats = widget.seats;
    final n = seats.length;
    switch (widget.kind) {
      case SceneKind.cafe:
        // Over 16: Table A, Table B... of up to 8 (two tables each).
        final groups = n > 16 ? _chunks(seats, 8) : [seats];
        return [
          for (var g = 0; g < groups.length; g++)
            _Page(
              _balanced(groups[g], math.max(1, (groups[g].length / 4).ceil())),
              caption: groups.length > 1 ? 'Table ${_letter(g)}' : null,
            ),
        ];
      case SceneKind.restaurant:
        final groups = n > 16 ? _chunks(seats, 8) : [seats];
        return [
          for (var g = 0; g < groups.length; g++)
            _Page([
              groups[g],
            ], caption: groups.length > 1 ? 'Table ${_letter(g)}' : null),
        ];
      case SceneKind.padel:
        // 4 per court; 5–7 people get a bench; 8+ book a court per 4.
        if (n <= 7) {
          return [
            _Page([seats.take(4).toList()], bench: seats.skip(4).toList()),
          ];
        }
        final courts = _chunks(seats, 4);
        return [
          for (var c = 0; c < courts.length; c++)
            _Page([courts[c]], caption: 'Court ${c + 1}', first: c),
        ];
      case SceneKind.bowling:
      case SceneKind.escapeRoom:
        // Up to 6 per lane or room, balanced; two per page.
        final units = _balanced(seats, math.max(1, (n / 6).ceil()));
        return [
          for (var p = 0; p < units.length; p += 2)
            _Page(units.sublist(p, math.min(p + 2, units.length)), first: p),
        ];
    }
  }

  String _summary() {
    final kind = switch (widget.kind) {
      SceneKind.cafe => 'Café table',
      SceneKind.restaurant => 'Dining table',
      SceneKind.padel => 'Padel court',
      SceneKind.bowling => 'Bowling lanes',
      SceneKind.escapeRoom => 'Escape rooms',
    };
    final people = widget.seats
        .map(
          (s) => [
            s.name,
            if (s.isHead) 'head of the table',
            if (s.badge != null) s.badge!.label,
          ].join(', '),
        )
        .join('; ');
    return '${widget.caption ?? kind}. $people';
  }

  @override
  Widget build(BuildContext context) {
    final pages = _pages();
    final page = _page.clamp(0, pages.length - 1);

    Widget scene(_Page p) => switch (widget.kind) {
      SceneKind.cafe => _CafeScene(page: p, centerLabel: widget.centerLabel),
      SceneKind.restaurant => _DiningScene(page: p),
      SceneKind.padel => _PadelScene(page: p),
      SceneKind.bowling => _LanesScene(page: p, first: widget.firstNumber),
      SceneKind.escapeRoom => _RoomsScene(page: p),
    };

    Widget drawing(_Page p) => ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        children: [
          scene(p),
          if ((p.caption ?? widget.caption) != null)
            PositionedDirectional(
              start: 10,
              top: 8,
              child: _Caption(p.caption ?? widget.caption!),
            ),
          if (widget.captionEnd != null)
            PositionedDirectional(
              end: 10,
              top: 8,
              child: _Caption(widget.captionEnd!),
            ),
        ],
      ),
    );

    // The summary label below already says who sits where, so the
    // drawing's own texts are hidden from screen readers.
    Widget framed(_Page p) => ExcludeSemantics(child: drawing(p));

    return Semantics(
      label: _summary(),
      container: true,
      child: pages.length == 1
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                framed(pages.first),
                if (pages.first.bench.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _Bench(seats: pages.first.bench),
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: _sceneHeight(widget.kind, pages.first),
                  child: PageView(
                    onPageChanged: (i) => setState(() => _page = i),
                    children: [
                      for (final p in pages)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: framed(p),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _Dots(count: pages.length, current: page),
              ],
            ),
    );
  }
}

/// Fixed scene heights from the design.
double _sceneHeight(SceneKind kind, _Page page) => switch (kind) {
  SceneKind.cafe => page.units.length > 2 ? 340 : 230,
  SceneKind.restaurant => page.count > 8 ? 220 : 230,
  SceneKind.padel => 200,
  SceneKind.bowling => 220,
  SceneKind.escapeRoom => 196,
};

bool _isDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

// ---------------------------------------------------------------------------
// Seats

/// An avatar with its badge and, in full size, the name under it. Small
/// seats show the name on tap.
class _Seat extends StatelessWidget {
  const _Seat({required this.seat, this.mini = false, this.showName = true});

  final SceneSeat seat;
  final bool mini;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final avatar = _Avatar(seat: seat, size: mini ? 28 : 40);
    if (mini || !showName) {
      return Tooltip(
        message: seat.name,
        triggerMode: TooltipTriggerMode.tap,
        child: avatar,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [avatar, const SizedBox(height: 2), _NameTag(seat.name)],
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.seat, required this.size});

  final SceneSeat seat;
  final double size;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final badge = seat.badge;
    final badgeSize = size < 32 ? 15.0 : 20.0;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: md.people[seat.colorIndex % md.people.length],
              shape: BoxShape.circle,
              border: Border.all(
                color: seat.isHead ? md.amber : Colors.white,
                width: seat.isHead ? 3 : (size < 32 ? 2 : 2.5),
              ),
            ),
            child: Text(
              seat.initial,
              style: context.amountStyle(size * .4, color: MatchDayColors.ink),
            ),
          ),
          if (badge != null)
            Positioned(
              right: -4,
              bottom: -4,
              child: Container(
                width: badgeSize,
                height: badgeSize,
                decoration: BoxDecoration(
                  color: badge == SeatBadge.waiting
                      ? md.amber
                      : const Color(0xFF3DA36A),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: Icon(
                  switch (badge) {
                    SeatBadge.done => Icons.check,
                    SeatBadge.waiting => Icons.schedule,
                    SeatBadge.birthday => Icons.cake_outlined,
                  },
                  size: badgeSize * .6,
                  color: badge == SeatBadge.waiting
                      ? MatchDayColors.ink
                      : Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NameTag extends StatelessWidget {
  const _NameTag(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xC70A0F14),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        name.toUpperCase(),
        maxLines: 1,
        style: context
            .amountStyle(11, color: Colors.white, weight: FontWeight.w600)
            .copyWith(height: 1, letterSpacing: 11 * .06),
      ),
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xB80A0F14),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text.toUpperCase(),
        style: context
            .amountStyle(11, color: Colors.white, weight: FontWeight.w600)
            .copyWith(letterSpacing: 11 * .1),
      ),
    );
  }
}

/// Places [child] so its avatar's centre lands on ([x], [y]).
Widget _placed(double x, double y, Widget child, {bool mini = false}) {
  final half = mini ? 14.0 : 20.0;
  return Positioned(
    left: x - 40,
    top: y - half,
    width: 80,
    child: Align(alignment: Alignment.topCenter, child: child),
  );
}

// ---------------------------------------------------------------------------
// Café: round tables on a tiled floor.

class _CafeScene extends StatelessWidget {
  const _CafeScene({required this.page, this.centerLabel});

  final _Page page;
  final String? centerLabel;

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final tables = page.units;
    final mini = page.count > 8;
    final height = _sceneHeight(SceneKind.cafe, page);
    final cols = tables.length == 1 ? 1 : 2;
    final rows = (tables.length / cols).ceil();

    return Container(
      height: height,
      color: dark ? const Color(0xFF191D22) : const Color(0xFFEFE9DF),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final children = <Widget>[];
          final seats = <Widget>[];
          final diameter = tables.length == 1 ? 100.0 : (mini ? 50.0 : 64.0);
          final ring = diameter / 2 + (mini ? 22 : 36);
          // Each row of tables gets an equal band, shifted up a little so
          // the name tags under the bottom seats still fit.
          final band = (height - 32) / rows;
          // Seats sit on an oval: as wide as the ring (wider for a single
          // table), no taller than the band allows.
          final rx = tables.length == 1 ? math.max(ring, w * .3) : ring;
          final ry = math.min(ring, band * .36);
          for (var t = 0; t < tables.length; t++) {
            final cx = w * ((t % cols) + .5) / cols;
            final cy = 20 + band * ((t ~/ cols) + .5);
            final label = tables.length == 1 ? centerLabel : null;
            children.add(
              Positioned(
                left: cx - diameter / 2,
                top: cy - diameter / 2,
                child: Container(
                  width: diameter,
                  height: diameter,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF73553A)
                        : const Color(0xFFC69A6B),
                    shape: BoxShape.circle,
                    boxShadow: const [
                      BoxShadow(color: Color(0x1F000000), offset: Offset(0, 4)),
                    ],
                  ),
                  child: label == null
                      ? null
                      : Text(
                          label,
                          style: context.amountStyle(
                            12,
                            color: dark
                                ? const Color(0xFFF3E6D4)
                                : const Color(0xFF3B2716),
                          ),
                        ),
                ),
              ),
            );
            final group = tables[t];
            for (var i = 0; i < group.length; i++) {
              // Start at the top and go round clockwise.
              final angle = -math.pi / 2 + i * 2 * math.pi / group.length;
              seats.add(
                _placed(
                  cx + rx * math.cos(angle),
                  cy + ry * math.sin(angle),
                  _Seat(seat: group[i], mini: mini),
                  mini: mini,
                ),
              );
            }
          }
          return Stack(children: [...children, ...seats]);
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Restaurant: one dining table on a wooden floor.

class _DiningScene extends StatelessWidget {
  const _DiningScene({required this.page});

  final _Page page;

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final all = page.units.first;
    final mini = all.length > 8;
    final height = _sceneHeight(SceneKind.restaurant, page);
    final head = all.where((s) => s.isHead).take(1).toList();
    final others = all.where((s) => !head.contains(s)).toList();
    final topRow = others.take((others.length / 2).ceil()).toList();
    final bottomRow = others.skip(topRow.length).toList();
    final perSide = math.max(topRow.length, 1);

    return Container(
      height: height,
      color: dark ? const Color(0xFF1A1F25) : const Color(0xFFEDE4D6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final left = w * (mini ? .14 : .2);
          final right =
              w * (head.isEmpty ? (mini ? .86 : .8) : (mini ? .8 : .72));
          final step = (right - left) / perSide;
          final tableHeight = mini ? 62.0 : 72.0;
          final cy = height * .52;
          final topY = height * (mini ? .28 : .2);
          final bottomY = height * (mini ? .77 : .8);
          double xAt(int i) => left + (i + .5) * step;
          final plate = dark
              ? const Color(0xFFD9D2C6)
              : const Color(0xFFFBF7F0);

          return Stack(
            children: [
              Positioned(
                left: left - 12,
                top: cy - tableHeight / 2,
                width: right - left + 24,
                height: tableHeight,
                child: Container(
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF6E5034)
                        : const Color(0xFFB9895B),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: const [
                      BoxShadow(color: Color(0x1F000000), offset: Offset(0, 4)),
                    ],
                  ),
                ),
              ),
              // A plate in front of each person (full size only).
              if (!mini)
                for (final (row, y) in [
                  (topRow, cy - tableHeight * .22),
                  (bottomRow, cy + tableHeight * .22),
                ])
                  for (var i = 0; i < row.length; i++)
                    Positioned(
                      left: xAt(i) - 11,
                      top: y - 11,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: plate,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: dark
                                ? const Color(0xFFBFB6A8)
                                : const Color(0xFFEDE5D8),
                            width: 4,
                          ),
                        ),
                      ),
                    ),
              for (var i = 0; i < topRow.length; i++)
                _placed(
                  xAt(i),
                  topY,
                  _Seat(seat: topRow[i], mini: mini),
                  mini: mini,
                ),
              for (var i = 0; i < bottomRow.length; i++)
                _placed(
                  xAt(i),
                  bottomY,
                  _Seat(seat: bottomRow[i], mini: mini),
                  mini: mini,
                ),
              for (final h in head)
                _placed(
                  math.min(right + (mini ? 30 : 56), w - 36),
                  cy,
                  _Seat(seat: h, mini: mini),
                  mini: mini,
                ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Padel: a blue court with glass walls and a net.

class _PadelScene extends StatelessWidget {
  const _PadelScene({required this.page});

  final _Page page;

  static const _spots = [(.24, .30), (.24, .72), (.76, .30), (.76, .72)];

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final players = page.units.first;
    const line = Color(0xB3FFFFFF);
    return Container(
      height: 200,
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1D4B76) : const Color(0xFF2D6CA6),
        border: Border.all(color: const Color(0x8CFFFFFF), width: 4),
        borderRadius: BorderRadius.circular(16),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          return Stack(
            children: [
              // Service boxes and centre lines.
              Positioned(
                left: 10,
                top: 10,
                bottom: 10,
                width: w * .32 - 10,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(color: line, width: 2),
                      top: BorderSide(color: line, width: 2),
                      bottom: BorderSide(color: line, width: 2),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 10,
                top: 10,
                bottom: 10,
                width: w * .32 - 10,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      right: BorderSide(color: line, width: 2),
                      top: BorderSide(color: line, width: 2),
                      bottom: BorderSide(color: line, width: 2),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: w * .32,
                right: w * .32,
                top: h / 2 - 1,
                height: 2,
                child: const ColoredBox(color: line),
              ),
              // The net.
              Positioned(
                left: w / 2 - 2,
                top: 4,
                bottom: 4,
                width: 4,
                child: const DashedLine(
                  color: Colors.white,
                  vertical: true,
                  thickness: 4,
                  dash: 3,
                  gap: 3,
                ),
              ),
              for (var i = 0; i < players.length && i < 4; i++)
                _placed(
                  w * _spots[i].$1,
                  h * _spots[i].$2,
                  _Seat(seat: players[i]),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The padel bench: who swaps in after the set.
class _Bench extends StatelessWidget {
  const _Bench({required this.seats});

  final List<SceneSeat> seats;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: md.scoreboard,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.airline_seat_recline_normal,
                size: 20,
                color: md.amber,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ON THE BENCH', style: context.overline()),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      for (final s in seats)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _Avatar(seat: s, size: 30),
                            const SizedBox(width: 6),
                            Text(s.name, style: context.text.bodyMedium),
                          ],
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

// ---------------------------------------------------------------------------
// Bowling: maple lanes with gutters, pins, and the turn order.

class _LanesScene extends StatelessWidget {
  const _LanesScene({required this.page, required this.first});

  final _Page page;
  final int first;

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final ink = dark ? const Color(0xFFF3E6D4) : const Color(0xFF3B2716);
    return Container(
      height: 220,
      color: const Color(0xFF2B2F36),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          for (var l = 0; l < page.units.length; l++) ...[
            if (l > 0) const SizedBox(width: 10),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: dark
                      ? const Color(0xFF6A5236)
                      : const Color(0xFFE2C597),
                  borderRadius: BorderRadius.circular(6),
                  border: const Border.symmetric(
                    vertical: BorderSide(color: Color(0xFF50555E), width: 8),
                  ),
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    const _Pins(),
                    const SizedBox(height: 8),
                    Text(
                      'LANE ${first + page.first + l}',
                      style: context
                          .amountStyle(12, color: ink)
                          .copyWith(letterSpacing: 12 * .12),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 4,
                        runSpacing: 6,
                        children: [
                          for (var i = 0; i < page.units[l].length; i++)
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _Seat(
                                  seat: page.units[l][i],
                                  showName: false,
                                  mini: true,
                                ),
                                Text(
                                  '${i + 1}',
                                  style: context.amountStyle(11, color: ink),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Ten pins in a triangle.
class _Pins extends StatelessWidget {
  const _Pins();

  @override
  Widget build(BuildContext context) {
    Widget pin() => Container(
      width: 8,
      height: 8,
      margin: const EdgeInsets.symmetric(horizontal: 1.5),
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0x40000000)),
      ),
    );
    return Column(
      children: [
        for (final count in [4, 3, 2, 1])
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(count, (_) => pin()),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Escape room: a floor plan with walls and a door.

class _RoomsScene extends StatelessWidget {
  const _RoomsScene({required this.page});

  final _Page page;

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final md = context.matchDay;
    final props = [
      (Icons.lock_outline, Icons.key_outlined),
      (Icons.extension_outlined, Icons.lock_outline),
    ];
    return Container(
      height: 196,
      color: dark ? const Color(0xFF191D22) : const Color(0xFFE6E1D8),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          for (var r = 0; r < page.units.length; r++) ...[
            if (r > 0) const SizedBox(width: 10),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: dark
                      ? const Color(0xFF242A31)
                      : const Color(0xFFF5F1EA),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: dark
                        ? const Color(0xFF7A8794)
                        : const Color(0xFF3A4048),
                    width: 6,
                  ),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    PositionedDirectional(
                      start: 0,
                      top: 0,
                      child: _Caption(
                        'Room ${String.fromCharCode(65 + page.first + r)}',
                      ),
                    ),
                    PositionedDirectional(
                      end: 8,
                      top: 30,
                      child: Icon(props[r % 2].$1, size: 20, color: md.muted),
                    ),
                    PositionedDirectional(
                      start: 10,
                      bottom: 12,
                      child: Icon(props[r % 2].$2, size: 20, color: md.muted),
                    ),
                    Align(
                      alignment: const Alignment(0, .25),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final s in page.units[r])
                              _Seat(seat: s, showName: false),
                          ],
                        ),
                      ),
                    ),
                    // The door.
                    Positioned(
                      bottom: -6,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(width: 40, height: 6, color: md.amber),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// Page dots under a scene with more than one unit.
class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    return Semantics(
      label: 'Page ${current + 1} of $count',
      container: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            Container(
              width: i == current ? 20 : 8,
              height: 8,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: i == current ? md.amber : md.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    );
  }
}
