import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/screens/bill/payment_panel.dart';
import 'package:rooga/services/fake_data.dart';

import '../helpers.dart';

Map<String, Object?> _member(String name, int position) => {
  'name': name,
  'colorIndex': position,
  'position': position,
};

/// A Café Nile outing as the database stores it, seen by [me]. Youssef
/// organises; Sara and Omar are invited. [joined] and [declined] say who
/// answered.
Outing _outing({
  required String me,
  String status = 'order',
  Set<String> joined = const {'youssef'},
  Set<String> declined = const {},
  Map<String, Object?> extra = const {},
}) {
  const venue = FakeData.cafeNile;
  return Outing.fromJson('-N1', {
    'name': 'Lunch',
    'organizerId': 'youssef',
    'status': status,
    'venueId': venue.id,
    'venue': {...venue.toFullJson(), 'id': venue.id},
    'members': {
      'youssef': _member('Youssef', 0),
      'sara': _member('Sara', 1),
      'omar': _member('Omar', 2),
    },
    'candidates': {
      venue.id: {...venue.toFullJson(), 'position': 0},
    },
    'joined': {for (final id in joined) id: true},
    'declined': {for (final id in declined) id: true},
    'orders': {
      'youssef': {'grill': 1},
    },
    'ordersConfirmed': {'youssef': true},
    ...extra,
  }, currentUserId: me);
}

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  group('someone not going (live data)', () {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('an invitee opens an outing with orders (${mode.name})', (
        tester,
      ) async {
        final outings = OutingsProvider([_outing(me: 'sara')]);
        await pumpRoute(
          tester,
          Routes.outing,
          arguments: '-N1',
          outings: outings,
          mode: mode,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Join outing'), findsOneWidget);
        expect(find.text('YOUR SHARE'), findsNothing);
      });
    }

    testWidgets('someone who declined sees no share and no bill button', (
      tester,
    ) async {
      final outings = OutingsProvider([
        _outing(me: 'sara', declined: {'sara'}),
      ]);
      await pumpRoute(
        tester,
        Routes.outing,
        arguments: '-N1',
        outings: outings,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('You turned this invite down.'), findsOneWidget);
      expect(find.text('YOUR SHARE'), findsNothing);
      expect(find.text('View bill'), findsNothing);
    });

    testWidgets('the bill opens without a payment panel', (tester) async {
      final outings = OutingsProvider([
        _outing(me: 'omar', status: 'confirmed'),
      ]);
      await pumpRoute(tester, Routes.bill, arguments: '-N1', outings: outings);
      expect(tester.takeException(), isNull);
      expect(find.text('The bill'), findsOneWidget);
      expect(find.byType(PaymentPanel), findsNothing);
    });
  });

  group('counts use the people going', () {
    testWidgets('the order card counts 2 of 2; the organizer can close', (
      tester,
    ) async {
      final outings = OutingsProvider([
        _outing(
          me: 'youssef',
          joined: {'youssef', 'sara'},
          extra: {
            'orders': {
              'youssef': {'grill': 1},
              'sara': {'mezze': 1},
            },
            'ordersConfirmed': {'youssef': true, 'sara': true},
          },
        ),
      ]);
      await pumpRoute(
        tester,
        Routes.outing,
        arguments: '-N1',
        outings: outings,
      );

      expect(find.text('2 of 2 ordered'), findsOneWidget);
      expect(find.text('Omar'), findsNothing, reason: 'not going yet');
      expect(
        find.text("1 friend hasn't answered the invite yet."),
        findsOneWidget,
      );
      await _tapText(tester, 'Close orders');
      expect(find.text('Close orders?'), findsOneWidget);
      await _tapText(tester, 'Close orders');
      expect(find.text('Orders are closed.'), findsOneWidget);
      expect(outings.byId('-N1').status, OutingStatus.deposits);
      expect(tester.takeException(), isNull);
    });

    testWidgets('who pays 0 lists only the people going', (tester) async {
      final outings = OutingsProvider([
        _outing(
          me: 'youssef',
          status: 'confirmed',
          joined: {'youssef', 'sara'},
        ),
      ]);
      await pumpRoute(tester, Routes.bill, arguments: '-N1', outings: outings);
      expect(find.text('2 people'), findsOneWidget, reason: 'Omar pending');
      await _tapText(tester, 'Review');
      expect(find.text('Who pays 0?'), findsOneWidget);
      expect(find.widgetWithText(SwitchListTile, 'Omar'), findsNothing);

      await tester.tap(find.widgetWithText(SwitchListTile, 'You'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SwitchListTile, 'Sara'));
      await tester.pumpAndSettle();
      expect(find.text('At least one person has to pay.'), findsOneWidget);
      final save = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Save and split again'),
      );
      expect(save.onPressed, isNull);
    });
  });

  testWidgets('the outing name is limited to 60 characters', (tester) async {
    await pumpRoute(tester, Routes.newOuting);
    final field = tester.widget<TextField>(
      find.widgetWithText(TextField, 'Name'),
    );
    expect(field.maxLength, 60);
  });
}
