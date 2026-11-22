// A standalone gallery of the Match Day widgets, for checking them on a phone
// in both themes. Not part of the app: run it with
//   flutter run -t lib/dev/widget_gallery.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../logic/money.dart';
import '../theme/app_theme.dart';
import '../widgets/flip_digits.dart';
import '../widgets/live_feed.dart';
import '../widgets/match_timeline.dart';
import '../widgets/receipt.dart';
import '../widgets/scoreboard_panel.dart';
import '../widgets/split_bar.dart';
import '../widgets/stadium_ticket.dart';
import '../widgets/status_chip.dart';
import '../widgets/venue_scene.dart';

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  runApp(const WidgetGallery());
}

class WidgetGallery extends StatefulWidget {
  const WidgetGallery({super.key});

  @override
  State<WidgetGallery> createState() => _WidgetGalleryState();
}

class _WidgetGalleryState extends State<WidgetGallery> {
  ThemeMode _mode = ThemeMode.light;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: _mode,
      home: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: Text('MATCH DAY WIDGETS', style: context.amountStyle(22)),
            actions: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) => setState(() => _mode = s.first),
                ),
              ),
            ],
          ),
          body: const _Gallery(),
        ),
      ),
    );
  }
}

class _Gallery extends StatelessWidget {
  const _Gallery();

  static const _seats4 = [
    SceneSeat(name: 'You', colorIndex: 0, badge: SeatBadge.waiting),
    SceneSeat(name: 'Sara', colorIndex: 1, badge: SeatBadge.done),
    SceneSeat(name: 'Omar', colorIndex: 2, badge: SeatBadge.done),
    SceneSeat(name: 'Ali', colorIndex: 3, badge: SeatBadge.done),
  ];

  static const _birthday = [
    SceneSeat(name: 'You', colorIndex: 0, badge: SeatBadge.done),
    SceneSeat(name: 'Sara', colorIndex: 1, badge: SeatBadge.done),
    SceneSeat(name: 'Omar', colorIndex: 2, badge: SeatBadge.waiting),
    SceneSeat(name: 'Ali', colorIndex: 3, badge: SeatBadge.waiting),
    SceneSeat(
      name: 'Mariam',
      colorIndex: 4,
      badge: SeatBadge.birthday,
      isHead: true,
    ),
  ];

  static const _big = [
    'You', 'Ali', 'Omar', 'Mariam', 'Nour', 'Karim', //
    'Hana', 'Tarek', 'Laila', 'Yara', 'Mona', 'Sara',
  ];

  @override
  Widget build(BuildContext context) {
    final twelve = [
      for (var i = 0; i < _big.length; i++)
        SceneSeat(
          name: _big[i],
          colorIndex: i,
          badge: i % 4 == 0 ? SeatBadge.waiting : SeatBadge.done,
          isHead: _big[i] == 'Sara',
        ),
    ];
    final eight = [
      for (var i = 0; i < 8; i++) SceneSeat(name: _big[i], colorIndex: i),
    ];
    final ten = [
      for (var i = 0; i < 10; i++) SceneSeat(name: _big[i], colorIndex: i),
    ];
    final six = [
      ..._seats4,
      const SceneSeat(name: 'Mariam', colorIndex: 4),
      const SceneSeat(name: 'Nour', colorIndex: 5),
    ];

    Widget section(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title.toUpperCase(), style: context.overline()),
          const SizedBox(height: 10),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            children[i],
          ],
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      children: [
        section('1 · Scoreboard panel + 2 · flip digits', [
          const ScoreboardPanel(
            label: 'Padel doubles · vote',
            value: '4 of 4 in',
            children: [
              ScoreboardRow(
                name: 'Smash Padel',
                lead: true,
                trailing: FlipDigits('3'),
              ),
              ScoreboardRow(
                name: 'Puzzle Box',
                trailing: FlipDigits('1', light: true),
              ),
              ScoreboardRow(
                name: 'Strike Alley',
                trailing: FlipDigits('0', light: true),
              ),
            ],
          ),
          ScoreboardPanel(
            label: 'Left to pay',
            value: 'Friday dinner',
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: const [
                    FlipDigits('2,333', size: FlipSize.l, unit: 'EGP'),
                  ],
                ),
              ),
            ],
          ),
        ]),
        section('5 · Match timeline', [
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: MatchTimeline.at(1),
            ),
          ),
          ScoreboardPanel(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: MatchTimeline.at(3, failed: 3, onScoreboard: true),
              ),
            ],
          ),
        ]),
        section('8 · Status chips', [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final s in ChipStatus.values) StatusChip(s)],
          ),
        ]),
        section('4 · Stadium tickets', [
          const StadiumTicket(
            stripStart: 'Invite · Mariam',
            stripEnd: 'Pay at venue',
            title: 'Bowling night',
            fields: [
              TicketField('Venue', 'Strike Alley'),
              TicketField('Admit', '4'),
              TicketField('Kick-off', '6 PM'),
            ],
            stubLabel: 'Sat',
            stubValue: '14',
          ),
          const SizedBox(height: 4),
          const StadiumTicket(
            stripStart: 'Booked · Café Nile',
            stripEnd: 'T7',
            title: 'Friday dinner',
            fields: [
              TicketField('Table', 'T7'),
              TicketField('Admit', '4'),
              TicketField('Kick-off', '8 PM'),
            ],
            stubLabel: 'Thu',
            stubValue: '12',
            scoreboard: true,
          ),
        ]),
        section('6 · Receipt + split bar', [
          const Receipt(
            lines: [
              ReceiptLine('Subtotal', '2,140 EGP'),
              ReceiptLine('Service 12% · VAT 14%', '593 EGP'),
              ReceiptLine('Deposits paid', '−400 EGP'),
              ReceiptLine('Left to pay', '2,333 EGP', strong: true),
            ],
            children: [
              SizedBox(height: 8),
              SplitBar(
                segments: [
                  SplitBarSegment(
                    label: 'Ali',
                    amount: Money(90800),
                    colorIndex: 3,
                  ),
                  SplitBarSegment(
                    label: 'You',
                    amount: Money(78000),
                    colorIndex: 0,
                  ),
                  SplitBarSegment(
                    label: 'Sara',
                    amount: Money(64500),
                    colorIndex: 1,
                  ),
                  SplitBarSegment(
                    label: 'Omar',
                    amount: Money(0),
                    colorIndex: 2,
                  ),
                ],
              ),
            ],
          ),
        ]),
        section('7 · Live feed', [
          const Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: LiveFeed(
                events: [
                  LiveFeedEvent(
                    time: '8:41',
                    who: 'Sara’s',
                    what: 'hawawshi served',
                  ),
                  LiveFeedEvent(
                    time: '8:36',
                    who: 'You',
                    what: 'added a grilled kofta plate',
                  ),
                  LiveFeedEvent(
                    time: '8:20',
                    who: 'Café Nile',
                    what: 'seated you at table T7',
                  ),
                ],
              ),
            ),
          ),
        ]),
        section('3 · Venue scenes', [
          const VenueScene(
            kind: SceneKind.cafe,
            seats: _seats4,
            caption: 'Table T7 · terrace',
            centerLabel: '3 / 4',
          ),
          const VenueScene(
            kind: SceneKind.restaurant,
            seats: _birthday,
            caption: 'Table R4 · rooftop',
          ),
          VenueScene(
            kind: SceneKind.restaurant,
            seats: twelve,
            caption: 'Long table · 12',
            captionEnd: '9 / 12 ordered',
          ),
          VenueScene(
            kind: SceneKind.padel,
            seats: six,
            caption: 'Court 2 · 1 hour',
          ),
          VenueScene(kind: SceneKind.bowling, seats: eight, firstNumber: 7),
          VenueScene(kind: SceneKind.escapeRoom, seats: ten),
        ]),
      ],
    );
  }
}
