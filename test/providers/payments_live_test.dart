import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/logic/money.dart';
import 'package:rooga/logic/split.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/providers/payments_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/services/backend_api.dart';

import 'outings_live_test.dart'
    show SharedDb, pendingJson, phone, seeded, settle;

/// The Paymob page the fake backend answers.
const checkout =
    'https://accept.paymob.com/unifiedcheckout/?publicKey=pk&clientSecret=cs';

/// A 200 answer from `/api/payments/paymob/start`.
http.Response started() =>
    http.Response(jsonEncode({'checkoutUrl': checkout}), 200);

void main() {
  /// Youssef (organizer) on an outing whose bill he has just closed.
  Future<(SharedDb, OutingsProvider)> billClosed() async {
    final db = seeded('-N4', {...pendingJson(), 'status': 'confirmed'});
    final youssef = await phone(db, 'youssef');
    await youssef.closeBill('-N4');
    await settle();
    return (db, youssef);
  }

  /// Pages the app opened in the browser.
  late List<Uri> opened;

  PaymentsProvider payments(
    OutingsProvider outings,
    UserProvider user,
    MockClientHandler handler, {
    Duration timeout = const Duration(seconds: 15),
  }) {
    opened = [];
    return PaymentsProvider(
      outings: outings,
      user: user,
      backend: BackendApi(
        baseUrl: 'https://backend.test',
        client: MockClient(handler),
        paymentTimeout: timeout,
      )..token = 'id-youssef',
      openUrl: (url) async {
        opened.add(url);
        return true;
      },
    );
  }

  test('card: starts Paymob, opens the page and waits until paid', () async {
    final (db, youssef) = await billClosed();
    final user = UserProvider(); // 240 points
    final requests = <http.Request>[];
    final pay = payments(youssef, user, (request) async {
      requests.add(request);
      return started();
    });
    final writesBefore = db.writes.length;
    final quote = pay.quote('-N4');
    expect(quote.method, PaymentMethod.online);
    expect(quote.pointsUsed, 200);

    await pay.pay('-N4');

    final request = requests.single;
    expect(
      request.url.toString(),
      'https://backend.test/api/payments/paymob/start',
    );
    expect(request.headers['Authorization'], 'Bearer id-youssef');
    final body = jsonDecode(request.body) as Map<String, Object?>;
    expect(body['outingId'], '-N4');
    expect(body['kind'], 'share');
    expect(body['amount'], quote.amountToPay.piastres);
    expect(body['pointsUsed'], 200);
    expect(opened.single.toString(), checkout);
    expect(pay.isWaiting('-N4'), isTrue);
    expect(pay.hasPaid('-N4'), isFalse, reason: 'only the webhook pays');
    expect(db.writes.length, writesBefore);
    expect(user.points, 240);

    // Paymob's webhook made the backend mark it paid: the live outing shows it.
    db.apply({'outings/-N4/paymentStatuses/youssef': 'paidOnline'});
    await settle();

    expect(pay.isWaiting('-N4'), isFalse);
    expect(pay.myStatus('-N4'), PaymentStatus.paidOnline);
    expect(user.points, 240 - 200 + quote.pointsEarned);
  });

  test('stopWaiting lets the member choose again', () async {
    final (_, youssef) = await billClosed();
    final pay = payments(youssef, UserProvider(), (_) async => started());
    await pay.pay('-N4');
    expect(pay.isWaiting('-N4'), isTrue);
    pay.selectMethod('-N4', PaymentMethod.cash);
    expect(pay.choiceFor('-N4').method, PaymentMethod.online);

    pay.stopWaiting('-N4');
    expect(pay.isWaiting('-N4'), isFalse);
    pay.selectMethod('-N4', PaymentMethod.cash);
    expect(pay.choiceFor('-N4').method, PaymentMethod.cash);
  });

  test('InstaPay is saved as pending, without points', () async {
    final (db, youssef) = await billClosed();
    final user = UserProvider();
    final pay = payments(youssef, user, (_) async => fail('no backend call'));
    pay.selectMethod('-N4', PaymentMethod.instapay);
    expect(pay.quote('-N4').pointsUsed, 0);
    expect(pay.quote('-N4').pointsEarned, 0);

    await pay.pay('-N4');
    await youssef.pendingWrites;

    expect(pay.myStatus('-N4'), PaymentStatus.instapayPending);
    expect(
      db.at('outings/-N4/paymentStatuses/youssef'),
      PaymentStatus.instapayPending.name,
    );
    expect(user.points, 240);
  });

  test('422 re-reads the outing and asks to check the new share', () async {
    final (db, youssef) = await billClosed();
    final pay = payments(youssef, UserProvider(), (_) async {
      // The share in the database is not the one the app showed.
      final share = 'outings/-N4/closedBill/shares/youssef';
      final deposit = db.at('$share/deposit')! as int;
      db.apply({
        '$share/beforeDeposit': deposit + 50000,
        '$share/toPay': 50000,
      });
      return http.Response(
        jsonEncode({
          'error': 'AMOUNT_MISMATCH',
          'message': 'Your share changed.',
          'expectedAmount': 40000,
        }),
        422,
      );
    });

    await expectLater(
      pay.pay('-N4'),
      throwsA(
        isA<BackendException>().having(
          (e) => e.message,
          'message',
          'Your share changed. Check the new amount.',
        ),
      ),
    );
    expect(pay.quote('-N4').share, const Money.egp(500), reason: 're-quoted');
    expect(pay.hasPaid('-N4'), isFalse);
    expect(pay.isWaiting('-N4'), isFalse);
    expect(opened, isEmpty);
  });

  test('a timeout says try again and changes nothing', () async {
    final (_, youssef) = await billClosed();
    final user = UserProvider();
    final pay = payments(
      youssef,
      user,
      (_) => Completer<http.Response>().future, // the answer never comes
      timeout: const Duration(milliseconds: 10),
    );

    await expectLater(
      pay.pay('-N4'),
      throwsA(
        isA<BackendException>().having((e) => e.code, 'code', 'NO_ANSWER'),
      ),
    );
    expect(pay.hasPaid('-N4'), isFalse);
    expect(pay.isPaying('-N4'), isFalse);
    expect(pay.isWaiting('-N4'), isFalse);
    expect(user.points, 240);
  });

  test('a double tap sends one request', () async {
    final (_, youssef) = await billClosed();
    var calls = 0;
    final answer = Completer<http.Response>();
    final pay = payments(youssef, UserProvider(), (request) {
      calls++;
      return answer.future;
    });

    final first = pay.pay('-N4');
    await Future<void>.delayed(Duration.zero);
    expect(pay.isPaying('-N4'), isTrue);
    await pay.pay('-N4'); // returns at once
    answer.complete(started());
    await first;
    expect(calls, 1);
  });

  test('a deposit is paid by card too and earns points', () async {
    final db = seeded('-N5', {
      ...pendingJson(),
      'status': 'deposits',
      'depositsPaid': {'sara': true},
    });
    final youssef = await phone(db, 'youssef');
    final user = UserProvider();
    final requests = <Map<String, Object?>>[];
    final pay = payments(youssef, user, (request) async {
      requests.add(jsonDecode(request.body) as Map<String, Object?>);
      return started();
    });

    await pay.payDeposit('-N5');

    final body = requests.single;
    final deposit = youssef.byId('-N5').depositAmount;
    expect(body['kind'], 'deposit');
    expect(body['amount'], deposit.piastres);
    expect(body['pointsUsed'], 0);
    expect(db.writes, isEmpty, reason: 'the backend writes it, not the app');
    expect(pay.isWaiting('-N5', deposit: true), isTrue);

    db.apply({'outings/-N5/depositsPaid/youssef': true});
    await settle();
    expect(pay.isWaiting('-N5', deposit: true), isFalse);
    expect(youssef.byId('-N5').hasPaidDeposit('youssef'), isTrue);
    expect(user.points, 240 + PointsRules.earnedFor(deposit));
  });

  test('a server without the Paymob keys: card isn\'t set up yet', () async {
    final (_, youssef) = await billClosed();
    final pay = payments(
      youssef,
      UserProvider(),
      (_) async => http.Response(
        jsonEncode({
          'error': 'PAYMOB_NOT_SET_UP',
          'message': "Card payments aren't set up on the server yet.",
        }),
        503,
      ),
    );
    await expectLater(
      pay.pay('-N4'),
      throwsA(
        isA<BackendException>().having(
          (e) => e.message,
          'message',
          contains("Card payments aren't set up yet"),
        ),
      ),
    );
    expect(pay.hasPaid('-N4'), isFalse);
    expect(pay.isPaying('-N4'), isFalse);
    expect(opened, isEmpty);
    // Card is off from now on, so the organizer can book without deposits.
    expect(pay.onlineAvailable, isFalse);
  });

  test(
    'a deposit on a server without the Paymob keys turns card off',
    () async {
      final db = seeded('-N5', {...pendingJson(), 'status': 'deposits'});
      final youssef = await phone(db, 'youssef');
      final pay = payments(
        youssef,
        UserProvider(),
        (_) async => http.Response(
          jsonEncode({'error': 'PAYMOB_NOT_SET_UP', 'message': 'x'}),
          503,
        ),
      );
      expect(pay.onlineAvailable, isTrue);
      await expectLater(
        pay.payDeposit('-N5'),
        throwsA(
          isA<BackendException>().having(
            (e) => e.message,
            'message',
            contains('You can pay by InstaPay'),
          ),
        ),
      );
      expect(pay.onlineAvailable, isFalse);
      expect(pay.isWaiting('-N5', deposit: true), isFalse);
    },
  );

  test('paid before the card page returns: points still applied', () async {
    final (db, youssef) = await billClosed();
    final user = UserProvider(); // 240 points
    final pay = PaymentsProvider(
      outings: youssef,
      user: user,
      backend: BackendApi(
        baseUrl: 'https://backend.test',
        client: MockClient((_) async => started()),
      )..token = 'id-youssef',
      openUrl: (url) async {
        // The webhook landed while the browser was open.
        db.apply({'outings/-N4/paymentStatuses/youssef': 'paidOnline'});
        await settle();
        return true;
      },
    );
    final quote = pay.quote('-N4');

    await pay.pay('-N4');

    expect(pay.isWaiting('-N4'), isFalse);
    expect(pay.myStatus('-N4'), PaymentStatus.paidOnline);
    expect(user.points, 240 - 200 + quote.pointsEarned);
  });

  test('without a backend, live deposits say so and write nothing', () async {
    final db = seeded('-N5', {
      ...pendingJson(),
      'status': 'deposits',
      'depositsPaid': {'sara': true},
    });
    final youssef = await phone(db, 'youssef');
    final pay = PaymentsProvider(outings: youssef, user: UserProvider());
    await expectLater(
      pay.payDeposit('-N5'),
      throwsA(
        isA<BackendException>().having(
          (e) => e.message,
          'message',
          contains("aren't set up yet"),
        ),
      ),
    );
    await youssef.pendingWrites;
    expect(db.writes, isEmpty);
    expect(youssef.byId('-N5').hasPaidDeposit('youssef'), isFalse);
  });

  test('without a backend, live card payments are off', () async {
    final (_, youssef) = await billClosed();
    final pay = PaymentsProvider(outings: youssef, user: UserProvider());
    expect(pay.onlineAvailable, isFalse);
    expect(pay.choiceFor('-N4').method, PaymentMethod.cash);
    pay.selectMethod('-N4', PaymentMethod.online);
    expect(pay.choiceFor('-N4').method, PaymentMethod.cash);
    pay.selectMethod('-N4', PaymentMethod.instapay);
    expect(pay.choiceFor('-N4').method, PaymentMethod.instapay);

    // The demo keeps its fake card payments.
    final demo = PaymentsProvider(
      outings: OutingsProvider(),
      user: UserProvider(),
    );
    expect(demo.onlineAvailable, isTrue);
    expect(demo.choiceFor('friday-dinner').method, PaymentMethod.online);
  });
}
