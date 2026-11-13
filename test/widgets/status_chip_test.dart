import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/widgets/status_chip.dart';

import '../helpers.dart';

void main() {
  test('every outing status has a chip with its own text', () {
    expect(
      {for (final s in OutingStatus.values) s: ChipStatus.forOuting(s).label},
      {
        OutingStatus.vote: 'Voting',
        OutingStatus.order: 'Ordering',
        OutingStatus.deposits: 'Deposits',
        OutingStatus.pendingVenue: 'Waiting',
        OutingStatus.rejected: 'Not accepted',
        OutingStatus.confirmed: 'Booked',
        OutingStatus.billClosed: 'Bill open',
        OutingStatus.settled: 'Settled',
        OutingStatus.cancelled: 'Cancelled',
      },
    );
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('the new chips show their label (${mode.name})', (
      tester,
    ) async {
      await pumpThemed(
        tester,
        const Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                StatusChip(ChipStatus.waiting),
                StatusChip(ChipStatus.notAccepted),
                StatusChip(ChipStatus.settled),
                StatusChip(ChipStatus.cancelled),
              ],
            ),
          ),
        ),
        mode: mode,
      );
      for (final label in ['Waiting', 'Not accepted', 'Settled', 'Cancelled']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
