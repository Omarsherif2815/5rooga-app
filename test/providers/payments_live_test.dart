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

/// A 200 answer from `/api/payments/online` for [body].
http.Response paid(Map<String, Object?> body, {required int balance}) =>
    http.Response(
      jsonEncode({
        'ok': true,
        'status': 'paidOnline',
        'amount': body['amount'],
        'pointsUsed': body['pointsUsed'],
        'pointsEarned': (body['amount']! as int) ~/ 1000,
        'balance': balance,
        'outingStatus': 'billClosed',
      }),
      200,
    );

void main() {
  /// Youssef (organizer) on an outing whose bill he has just closed.
  Future<(SharedDb, OutingsProvider)> billClosed() async {
    final db = seeded('-N4', {...pendingJson(), 'status': 'confirmed'});
    final youssef = await phone(db, 'youssef');
    await youssef.closeBill('-N4');
    await settle();
    return (db, youssef);
  }

  PaymentsProvider payments(
    OutingsProvider outings,
    UserProvider user,
    MockClientHandler handler, {
    Duration timeout = const Duration(seconds: 15),
  }) => PaymentsProvider(
    outings: outings,
    user: user,
    backend: BackendApi(
      baseUrl: 'https://backend.test',
      client: MockClient(handler),
      paymentTimeout: timeout,
    )..token = 'id-youssef',
  );

  test('success sends the share and sets points from balance', () async {
    final (_, youssef) = await billClosed();
    final user = UserProvider(); // 240 points
    final requests = <http.Request>[];
    final pay = payments(youssef, user, (request) async {
      requests.add(request);
      return paid(jsonDecode(request.body), balance: 116);
    });
    final quote = pay.quote('-N4');
    expect(quote.pointsUsed, 200);

    final done = await pay.pay('-N4');

    final request = requests.single;
    expect(request.url.toString(), 'https://backend.test/api/payments/online');
    expect(request.headers['Authorization'], 'Bearer id-youssef');
    final body = jsonDecode(request.body) as Map<String, Object?>;
    expect(body['outingId'], '-N4');
    expect(body['kind'], 'share');
    expect(body['amount'], quote.amountToPay.piastres);
    expect(body['pointsUsed'], 200);
    expect(user.points, 116, reason: 'from the backend, not worked out here');
    expect(done.amountToPay, quote.amountToPay);
    expect(pay.myStatus('-N4'), PaymentStatus.paidOnline);
    expect(pay.isPaying('-N4'), isFalse);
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
    answer.complete(paid({'amount': 1000, 'pointsUsed': 0}, balance: 1));
    await first;
    expect(calls, 1);
  });

  test('a deposit goes through the backend and earns points', () async {
    final db = seeded('-N5', {
      ...pendingJson(),
      'status': 'deposits',
      'depositsPaid': {'sara': true},
    });
    final youssef = await phone(db, 'youssef');
    final user = UserProvider();
    final requests = <Map<String, Object?>>[];
    final pay = payments(youssef, user, (request) async {
      final body = jsonDecode(request.body) as Map<String, Object?>;
      requests.add(body);
      return paid(body, balance: 260);
    });

    await pay.payDeposit('-N5');

    final body = requests.single;
    expect(body['kind'], 'deposit');
    expect(body['amount'], youssef.byId('-N5').depositAmount.piastres);
    expect(body['pointsUsed'], 0);
    expect(db.writes, isEmpty, reason: 'the backend writes it, not the app');
    expect(youssef.byId('-N5').hasPaidDeposit('youssef'), isTrue);
    expect(user.points, 260);
  });

  test('a backend without its keys answers 503: its message shows', () async {
    final (_, youssef) = await billClosed();
    final pay = payments(
      youssef,
      UserProvider(),
      (_) async => http.Response(
        jsonEncode({
          'error': 'NOT_CONFIGURED',
          'message': "Online payments aren't set up yet.",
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
          "Online payments aren't set up yet.",
        ),
      ),
    );
    expect(pay.hasPaid('-N4'), isFalse);
    expect(pay.isPaying('-N4'), isFalse);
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

  test('without a backend, live online payments are off', () async {
    final (_, youssef) = await billClosed();
    final pay = PaymentsProvider(outings: youssef, user: UserProvider());
    expect(pay.onlineAvailable, isFalse);
    expect(pay.choiceFor('-N4').method, PaymentMethod.cash);
    pay.selectMethod('-N4', PaymentMethod.online);
    expect(pay.choiceFor('-N4').method, PaymentMethod.cash);

    // The demo keeps its fake online payments.
    final demo = PaymentsProvider(
      outings: OutingsProvider(),
      user: UserProvider(),
    );
    expect(demo.onlineAvailable, isTrue);
    expect(demo.choiceFor('friday-dinner').method, PaymentMethod.online);
  });
}
