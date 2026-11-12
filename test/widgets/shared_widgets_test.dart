import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/widgets/amount_text.dart';
import 'package:rooga/widgets/person_avatar.dart';
import 'package:rooga/widgets/split_bar.dart';
import 'package:rooga/widgets/status_chip.dart';
import 'package:rooga/widgets/ticket_card.dart';

import '../helpers.dart';

void main() {
  testWidgets('AmountText formats money', (tester) async {
    await pumpThemed(tester, const Scaffold(body: AmountText(Money.egp(2333))));
    expect(find.text('2,333 EGP'), findsOneWidget);
  });

  testWidgets('SplitBar leaves out people who pay 0', (tester) async {
    await pumpThemed(
      tester,
      const Scaffold(
        body: SplitBar(
          segments: [
            SplitBarSegment(
              label: 'You',
              amount: Money.egp(780),
              colorIndex: 0,
            ),
            SplitBarSegment(label: 'Omar', amount: Money.zero, colorIndex: 3),
            SplitBarSegment(
              label: 'Ali',
              amount: Money.egp(908),
              colorIndex: 2,
            ),
          ],
        ),
      ),
    );

    expect(
      find.bySemanticsLabel('Split: You 780 EGP, Ali 908 EGP'),
      findsOneWidget,
    );
    expect(find.byType(Expanded), findsNWidgets(2));
    expect(tester.getSize(find.byType(SplitBar)).height, 12);
  });

  testWidgets('StatusChip shows its label and is 28 dp high', (tester) async {
    await pumpThemed(
      tester,
      const Scaffold(body: Center(child: StatusChip(ChipStatus.cashPending))),
    );
    expect(find.text('Cash pending'), findsOneWidget);
    expect(tester.getSize(find.byType(StatusChip)).height, 28);
    // As wide as its label, not the whole screen.
    expect(tester.getSize(find.byType(StatusChip)).width, lessThan(200));
  });

  testWidgets('PersonAvatar shows the first letter', (tester) async {
    await pumpThemed(
      tester,
      const Scaffold(
        body: Center(child: PersonAvatar(name: 'sara', colorIndex: 1)),
      ),
    );
    expect(find.text('S'), findsOneWidget);
    expect(tester.getSize(find.byType(PersonAvatar)), const Size(36, 36));
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('TicketCard lays out both ways (${mode.name})', (tester) async {
      await pumpThemed(
        tester,
        const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [
                TicketCard(first: Text('Top'), second: Text('Bottom')),
                TicketCard.sideways(
                  first: Text('Invite'),
                  second: Text('Join'),
                ),
              ],
            ),
          ),
        ),
        mode: mode,
      );
      expect(find.text('Top'), findsOneWidget);
      expect(find.text('Join'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
