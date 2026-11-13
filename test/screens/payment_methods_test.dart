import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/providers/payments_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/router.dart';
import 'package:rooga/screens/bill/payment_panel.dart';
import 'package:rooga/services/backend_api.dart';

import '../helpers.dart';
import '../providers/outings_live_test.dart'
    show SharedDb, pendingJson, phone, seeded, settle;

/// Change #19: Card · InstaPay · Cash on the bill.
void main() {
  Finder payButton() => find.byType(FilledButton);
  String payLabel(WidgetTester tester) =>
      ((tester.widget<FilledButton>(payButton()).child!) as Text).data!;

  testWidgets('the bill offers Card, InstaPay and Cash', (tester) async {
    await pumpRoute(tester, Routes.bill, arguments: 'friday-dinner');
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();

    expect(find.text('Card'), findsOneWidget);
    expect(find.text('InstaPay'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);

    await tester.tap(find.text('InstaPay'));
    await tester.pumpAndSettle();
    final points = tester.widget<Switch>(find.byType(Switch));
    expect(points.value, isFalse, reason: 'points are for card only');
    expect(points.onChanged, isNull);
    // The demo venue has an InstaPay address.
    expect(find.textContaining('cafenile@instapay'), findsOneWidget);
    expect(find.byTooltip('Copy the InstaPay address'), findsOneWidget);
    expect(payLabel(tester), 'Paid 780 EGP by InstaPay');
  });

  testWidgets('InstaPay stays pending until the venue confirms', (
    tester,
  ) async {
    await pumpRoute(tester, Routes.bill, arguments: 'friday-dinner');
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('InstaPay'));
    await tester.pumpAndSettle();

    await tester.tap(payButton());
    await tester.pumpAndSettle();
    expect(find.text('Paid by InstaPay?'), findsOneWidget);
    await tester.tap(find.text('Yes, I sent it'));
    await tester.pumpAndSettle();

    expect(payLabel(tester), 'InstaPay pending · venue to confirm');
    expect(find.text('InstaPay · venue to confirm'), findsOneWidget);
    expect(tester.widget<FilledButton>(payButton()).onPressed, isNull);
  });

  testWidgets('a live card payment waits until the outing shows Paid', (
    tester,
  ) async {
    late SharedDb db;
    late OutingsProvider outings;
    final opened = <Uri>[];
    final user = UserProvider();
    late PaymentsProvider payments;
    await tester.runAsync(() async {
      db = seeded('-N4', {...pendingJson(), 'status': 'confirmed'});
      outings = await phone(db, 'youssef');
      await outings.closeBill('-N4');
      await settle();
    });
    payments = PaymentsProvider(
      outings: outings,
      user: user,
      backend: BackendApi(
        baseUrl: 'https://backend.test',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'checkoutUrl': 'https://accept.paymob.com/x'}),
            200,
          ),
        ),
      ),
      openUrl: (url) async {
        opened.add(url);
        return true;
      },
    );

    await pumpThemed(
      tester,
      MultiProvider(
        providers: [
          ChangeNotifierProvider<OutingsProvider>.value(value: outings),
          ChangeNotifierProvider<UserProvider>.value(value: user),
          ChangeNotifierProvider<PaymentsProvider>.value(value: payments),
        ],
        child: const Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: PaymentPanel(outingId: '-N4'),
          ),
        ),
      ),
    );
    final quote = payments.quote('-N4');
    final amount = quote.amountToPay.format();
    expect(find.textContaining('Paying by card'), findsOneWidget);

    await tester.tap(payButton());
    await tester.pumpAndSettle();
    expect(find.textContaining("Opens Paymob's card page"), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('Pay $amount'));
      await tester.pump();
      await settle();
    });
    // The sheet closes (no pumpAndSettle: the progress bar keeps moving).
    await tester.pump(const Duration(seconds: 1));

    expect(opened.single.toString(), 'https://accept.paymob.com/x');
    expect(payLabel(tester), 'Waiting for the payment…');
    expect(tester.widget<FilledButton>(payButton()).onPressed, isNull);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    // The webhook marked it paid; the live outing brings it.
    await tester.runAsync(() async {
      db.apply({'outings/-N4/paymentStatuses/youssef': 'paidOnline'});
      await settle();
    });
    await tester.pump();
    expect(payments.myStatus('-N4'), PaymentStatus.paidOnline);
    expect(payLabel(tester), 'Paid $amount by card');
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(user.points, 240 - quote.pointsUsed + quote.pointsEarned);
  });
}
