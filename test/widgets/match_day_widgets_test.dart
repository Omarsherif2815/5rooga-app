import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/theme/app_theme.dart';
import 'package:rooga/widgets/flip_digits.dart';
import 'package:rooga/widgets/live_feed.dart';
import 'package:rooga/widgets/match_timeline.dart';
import 'package:rooga/widgets/receipt.dart';
import 'package:rooga/widgets/scoreboard_panel.dart';
import 'package:rooga/widgets/split_bar.dart';
import 'package:rooga/widgets/stadium_ticket.dart';
import 'package:rooga/widgets/status_chip.dart';
import 'package:rooga/widgets/venue_scene.dart';

/// Shows [child] on a 390 dp wide phone in the light or dark theme.
Future<void> pumpIn(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(brightness),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: child,
        ),
      ),
    ),
  );
}

/// Runs [body] once in each theme.
void bothThemes(
  String description,
  Future<void> Function(WidgetTester tester, Brightness brightness) body,
) {
  for (final brightness in Brightness.values) {
    testWidgets('$description (${brightness.name})', (tester) async {
      await body(tester, brightness);
    });
  }
}

const _names = [
  'You',
  'Sara',
  'Omar',
  'Ali',
  'Mariam',
  'Nour',
  'Karim',
  'Hana',
  'Tarek',
  'Laila',
  'Yara',
  'Mona',
  'Adam',
  'Salma',
  'Ziad',
  'Farida',
  'Malak',
  'Hassan',
  'Rana',
  'Seif',
];

List<SceneSeat> _seats(int count) => [
  for (var i = 0; i < count; i++)
    SceneSeat(
      name: _names[i],
      colorIndex: i,
      badge: i.isEven ? SeatBadge.done : SeatBadge.waiting,
      isHead: i == count - 1,
    ),
];

void main() {
  group('StatusChip', () {
    bothThemes('shows every status as an icon and a word in capitals', (
      tester,
      brightness,
    ) async {
      await pumpIn(
        tester,
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [for (final s in ChipStatus.values) StatusChip(s)],
        ),
        brightness: brightness,
      );
      expect(find.text('PAID BY CARD'), findsOneWidget);
      expect(find.text('NOT ACCEPTED'), findsOneWidget);
      expect(find.byIcon(Icons.cake_outlined), findsOneWidget);
      expect(find.bySemanticsLabel('InstaPay pending'), findsOneWidget);
    });

    testWidgets('every status has its own label', (tester) async {
      expect(ChipStatus.values.map((s) => s.label).toSet().length, 19);
    });
  });

  group('SplitBar', () {
    bothThemes('labels each slice with the initial and whole pounds', (
      tester,
      brightness,
    ) async {
      await pumpIn(
        tester,
        const SplitBar(
          segments: [
            SplitBarSegment(label: 'Ali', amount: Money(90800), colorIndex: 3),
            SplitBarSegment(label: 'You', amount: Money(78000), colorIndex: 0),
            SplitBarSegment(label: 'Sara', amount: Money(64500), colorIndex: 1),
            SplitBarSegment(label: 'Omar', amount: Money(0), colorIndex: 2),
          ],
        ),
        brightness: brightness,
      );
      expect(find.text('908'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
      // People who pay 0 are left out.
      expect(find.text('O'), findsNothing);
      expect(
        find.bySemanticsLabel('Split: Ali 908 EGP, You 780 EGP, Sara 645 EGP'),
        findsOneWidget,
      );
    });
  });

  group('ScoreboardPanel and FlipDigits', () {
    bothThemes('shows the header, the lead row and the digits', (
      tester,
      brightness,
    ) async {
      await pumpIn(
        tester,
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
          ],
        ),
        brightness: brightness,
      );
      expect(find.text('PADEL DOUBLES · VOTE'), findsOneWidget);
      expect(find.text('4 OF 4 IN'), findsOneWidget);
      expect(find.text('SMASH PADEL'), findsOneWidget);
      expect(find.bySemanticsLabel('3'), findsOneWidget);
    });

    testWidgets('draws punctuation without a tile and reads the unit', (
      tester,
    ) async {
      await pumpIn(
        tester,
        const FlipDigits('2,333', size: FlipSize.l, unit: 'EGP'),
      );
      expect(find.text(','), findsOneWidget);
      expect(find.text('3'), findsNWidgets(3));
      expect(find.bySemanticsLabel('2,333 EGP'), findsOneWidget);
    });
  });

  group('MatchTimeline', () {
    bothThemes('says which step is now', (tester, brightness) async {
      await pumpIn(tester, MatchTimeline.at(1), brightness: brightness);
      expect(find.text('ORDER'), findsOneWidget);
      expect(find.bySemanticsLabel('Step 2 of 5: Order'), findsOneWidget);
    });

    testWidgets('marks a failed step', (tester) async {
      await pumpIn(tester, MatchTimeline.at(3, failed: 3, onScoreboard: true));
      expect(
        find.bySemanticsLabel('Step 4 of 5: Booked, failed'),
        findsOneWidget,
      );
    });
  });

  group('StadiumTicket', () {
    bothThemes('shows the strip, title, fields and stub', (
      tester,
      brightness,
    ) async {
      await pumpIn(
        tester,
        const Column(
          children: [
            StadiumTicket(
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
            SizedBox(height: 24),
            StadiumTicket(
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
          ],
        ),
        brightness: brightness,
      );
      expect(find.text('BOWLING NIGHT'), findsOneWidget);
      expect(find.text('KICK-OFF'), findsNWidgets(2));
      expect(find.text('14'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Receipt and LiveFeed', () {
    bothThemes('prints the lines and the feed', (tester, brightness) async {
      await pumpIn(
        tester,
        const Column(
          children: [
            Receipt(
              lines: [
                ReceiptLine('Subtotal', '2,140 EGP'),
                ReceiptLine('Service 12% · VAT 14%', '593 EGP'),
                ReceiptLine('Deposits paid', '−400 EGP'),
                ReceiptLine('Left to pay', '2,333 EGP', strong: true),
              ],
            ),
            LiveFeed(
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
              ],
            ),
          ],
        ),
        brightness: brightness,
      );
      expect(find.text('−400 EGP'), findsOneWidget);
      expect(find.text('8:41'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('VenueScene', () {
    for (final kind in SceneKind.values) {
      for (final count in [4, 6, 12, 20]) {
        bothThemes('${kind.name} with $count people lays out', (
          tester,
          brightness,
        ) async {
          await pumpIn(
            tester,
            VenueScene(
              kind: kind,
              seats: _seats(count),
              caption: 'Table T7',
              centerLabel: '3 / 4',
            ),
            brightness: brightness,
          );
          expect(tester.takeException(), isNull);
          expect(find.bySemanticsLabel(RegExp('You, done')), findsOneWidget);
        });
      }
    }

    testWidgets('full seats show names up to 8 people', (tester) async {
      await pumpIn(tester, VenueScene(kind: SceneKind.cafe, seats: _seats(4)));
      expect(find.text('SARA'), findsOneWidget);
    });

    testWidgets('9 to 16 people get small seats, names on tap', (tester) async {
      await pumpIn(
        tester,
        VenueScene(kind: SceneKind.restaurant, seats: _seats(12)),
      );
      expect(find.text('SARA'), findsNothing);
      expect(find.byTooltip('Sara'), findsOneWidget);
    });

    testWidgets('over 16 people split into tables with a pager', (
      tester,
    ) async {
      await pumpIn(tester, VenueScene(kind: SceneKind.cafe, seats: _seats(20)));
      expect(find.text('TABLE A'), findsOneWidget);
      expect(find.bySemanticsLabel('Page 1 of 3'), findsOneWidget);
    });

    testWidgets('padel puts 5 to 7 people on a bench', (tester) async {
      await pumpIn(tester, VenueScene(kind: SceneKind.padel, seats: _seats(6)));
      expect(find.text('ON THE BENCH'), findsOneWidget);
      expect(find.text('Mariam'), findsOneWidget);
    });

    testWidgets('bowling numbers the lanes and the turns', (tester) async {
      await pumpIn(
        tester,
        VenueScene(kind: SceneKind.bowling, seats: _seats(8), firstNumber: 7),
      );
      expect(find.text('LANE 7'), findsOneWidget);
      expect(find.text('LANE 8'), findsOneWidget);
      expect(find.text('4'), findsNWidgets(2));
    });
  });
}
