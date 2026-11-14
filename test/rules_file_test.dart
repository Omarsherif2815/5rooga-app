import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/fake_data.dart';
import 'package:rooga/services/outing_writes.dart';
import 'package:rooga/services/users_api.dart';
import 'package:rooga/widgets/edit_profile_sheet.dart' show maxNoteLength;

/// Checks `database.rules.json` before it is pasted into the Firebase
/// console (P1-T10): it must be valid JSON, every path the phase-1 code
/// writes must have a `.write` rule, and the lists in the rules (venue kinds,
/// roles, username letters) must match the app's. From P3-T9 it also
/// checks the outing write paths, and from P4-T11 that deposits, payments
/// and points are backend-only.
void main() {
  final rules =
      (jsonDecode(File('database.rules.json').readAsStringSync())
              as Map<String, dynamic>)['rules']
          as Map<String, dynamic>;

  // A fake client that fails if anything tries the network.
  final db = DbApi(
    baseUrl: 'https://example.test',
    client: MockClient((_) async => http.Response('no network in tests', 500)),
  );

  /// The rule node for [path] (wildcards like `$uid` match any key), plus
  /// whether any node on the way grants `.write`.
  ({Map<String, dynamic>? node, bool writable}) walk(String path) {
    Map<String, dynamic>? node = rules;
    var writable = false;
    for (final key in path.split('/')) {
      final next =
          node![key] ??
          node.entries
              .where((e) => e.key.startsWith(r'$'))
              .map((e) => e.value)
              .firstOrNull;
      if (next is! Map<String, dynamic>) return (node: null, writable: false);
      node = next;
      if (node.containsKey('.write')) writable = true;
    }
    return (node: node, writable: writable);
  }

  String validate(String path) => walk(path).node!['.validate'] as String;

  test('is valid JSON with a top-level "rules" object', () {
    expect(rules, isNotEmpty);
  });

  test('every phase-1 write path has a .write rule', () {
    const user = AppUser(
      id: 'u1',
      name: 'Youssef',
      email: 'youssef@5rooga.test',
      role: UserRole.member,
      username: 'youssef',
    );
    final paths = [
      ...UsersApi(db).profilePaths(user).keys,
      'users/u1/photoUrl',
      'friendRequests/u2/u1',
      'venues/v1',
      'menus/v1',
    ];
    for (final path in paths) {
      expect(walk(path).writable, isTrue, reason: path);
    }
  });

  test('venue kinds match VenueKind', () {
    final rule = validate(r'venues/v1/kind');
    for (final kind in VenueKind.values) {
      expect(rule, contains(kind.name), reason: kind.name);
    }
  });

  test('favourite kinds match VenueKind; notes fit the sheet', () {
    final rule = validate(r'users/u1/favourites/padel');
    for (final kind in VenueKind.values) {
      expect(rule, contains(kind.name), reason: kind.name);
    }
    expect(validate('users/u1/bio'), contains('<= $maxNoteLength'));
    expect(validate('users/u1/diet'), contains('<= $maxNoteLength'));
  });

  test('the app can only make member accounts; the admin makes managers', () {
    expect(
      validate(r'users/u1/role'),
      "(data.exists() && data.val() === newData.val()) || "
      "(!data.exists() && newData.val() === '${UserRole.member.name}')",
    );
    // Nobody links themselves to a venue: venueManagers has no app rule,
    // and users/{uid}/venueId can't change.
    expect(rules.containsKey('venueManagers'), isFalse);
    expect(
      validate(r'users/u1/venueId'),
      contains('data.val() === newData.val()'),
    );
  });

  test('every venue has a manager: no organizer-as-venue clauses', () {
    expect(jsonEncode(rules), isNot(contains("!root.child('venueManagers/")));
  });

  test('a blocked person can see only their own block, and not invite', () {
    final blocked = walk(r'users/u1/blocked/u2').node!;
    expect(blocked['.read'], r'auth != null && auth.uid === $otherUid');
    expect(
      validate(r'outings/o1/members/u2'),
      contains(r"!root.child('users/' + $uid + '/blocked/' + "),
    );
  });

  test('every rule has balanced parentheses', () {
    void check(Object? node, String at) {
      if (node is Map<String, dynamic>) {
        node.forEach((k, v) => check(v, '$at/$k'));
      } else if (node is String) {
        var depth = 0;
        for (final c in node.split('')) {
          if (c == '(') depth++;
          if (c == ')') depth--;
          expect(depth, greaterThanOrEqualTo(0), reason: at);
        }
        expect(depth, 0, reason: at);
      }
    }

    check(rules, '');
  });

  /// True when a node below `outings/$oid` grants `.write` for [path]: after
  /// create every child the app writes needs its own rule (§9), so the
  /// create rule on `$oid` doesn't count.
  bool outingChildWritable(String path) {
    Map<String, dynamic>? node = rules;
    final keys = path.split('/');
    for (final (i, key) in keys.indexed) {
      final next =
          node![key] ??
          node.entries
              .where((e) => e.key.startsWith(r'$'))
              .map((e) => e.value)
              .firstOrNull;
      if (next is! Map<String, dynamic>) return false;
      node = next;
      if (i >= 2 && node.containsKey('.write')) return true;
    }
    return false;
  }

  test('every phase-3 outing write path has its own .write rule', () {
    const oid = '-Nx1';
    final outing = Outing(
      id: oid,
      name: 'Friday dinner',
      date: DateTime(2026, 12, 4, 20),
      organizerId: 'youssef',
      status: OutingStatus.deposits,
      members: const [FakeData.youssef, FakeData.sara],
      currentUserId: 'youssef',
      candidates: const [FakeData.cafeNile],
      venue: FakeData.cafeNile,
    );
    final writes = <Map<String, Object?>>[
      OutingWrites.invite(outing, const [FakeData.omar]),
      OutingWrites.join(oid, 'sara'),
      OutingWrites.decline(oid, 'sara'),
      OutingWrites.vote(oid, 'sara', 'cafe-nile'),
      OutingWrites.closeVote(oid, FakeData.cafeNile, OutingStatus.order),
      OutingWrites.confirmOrder(
        oid,
        'sara',
        own: const {'mezze': 1},
        shared: const {'grill': 1},
      ),
      OutingWrites.advance(oid, OutingStatus.pendingVenue),
      OutingWrites.accept(oid, FakeData.cafeNile, tableLabel: 'table 7'),
      OutingWrites.reject(oid, 'Full that night'),
      OutingWrites.askAgain(oid),
      OutingWrites.cancel(oid),
      OutingWrites.setDate(oid, DateTime(2026, 12, 4, 20)),
      OutingWrites.setExceptions(oid, const {'omar': 'Birthday'}, note: 'x'),
      OutingWrites.depositByInstapay(oid, 'sara'),
      OutingWrites.confirmDeposit(oid, 'sara'),
    ];
    for (final path in writes.expand((w) => w.keys)) {
      if (path.startsWith('userOutings/')) {
        expect(walk(path).writable, isTrue, reason: path);
      } else {
        expect(outingChildWritable(path), isTrue, reason: path);
      }
    }
  });

  // P4-T11: deposits, payments and points are backend-only (the Admin SDK
  // bypasses the rules), so no client may write them.
  test('members cannot write deposits, payments or points', () {
    for (final path in [
      'outings/o1/payments/u1/share',
      'outings/o1/paidOnline/u1',
    ]) {
      expect(outingChildWritable(path), isFalse, reason: path);
    }
    for (final path in ['loyalty/u1/points', 'pointsHistory/u1/h1']) {
      expect(walk(path).writable, isFalse, reason: path);
    }
  });

  // #29: a deposit can be sent by InstaPay. The member may only say
  // "pending"; only the venue's manager marks it paid (card deposits stay
  // backend-only) and then books the outing.
  test('InstaPay deposits: member marks pending, the manager confirms', () {
    final pending =
        walk('outings/o1/depositsPending/u1').node!['.write'] as String;
    expect(pending, contains("auth.uid === \$uid"));
    expect(pending, contains("/status').val() === 'deposits'"));
    final paid = walk('outings/o1/depositsPaid/u1').node!['.write'] as String;
    expect(paid, contains('venueManagers/'));
    expect(paid, isNot(contains('auth.uid === \$uid')));
    expect(paid, contains("/depositsPending/' + \$uid).exists()"));
    final status = walk(r'outings/o1/status').node!['.write'] as String;
    expect(
      status,
      contains(
        "auth.uid) && data.val() === 'deposits' && "
        "newData.val() === 'confirmed')",
      ),
    );
    expect(
      (walk('outings/\$oid').node!['.write'] as String),
      contains("!newData.child('depositsPending').exists()"),
    );
  });

  // #19: InstaPay works like cash. The member may only say "pending";
  // only the venue's manager confirms it.
  test('InstaPay: member writes pending, only the manager confirms', () {
    final write =
        walk(r'outings/o1/paymentStatuses/u1').node!['.write'] as String;
    final [member, manager] = write.split('|| ((root.child');
    expect(
      member,
      contains(
        "(newData.val() === 'cashPending' || "
        "newData.val() === 'instapayPending')",
      ),
    );
    expect(member, isNot(contains('paidInstapay')));
    expect(member, isNot(contains('paidCash')));
    expect(manager, contains("venueManagers/"));
    expect(
      manager,
      contains(
        "(data.val() === 'instapayPending' && "
        "newData.val() === 'paidInstapay')",
      ),
    );
    expect(
      validate('venues/v1/instapay'),
      contains('newData.val().length <= 60'),
    );
  });

  test('an ordinary member can no longer move a deposits outing on', () {
    final status = walk(r'outings/o1/status').node!['.write'] as String;
    expect(
      status,
      isNot(
        contains(
          "'/members/' + auth.uid).exists() && data.val() === 'deposits'",
        ),
      ),
    );
  });

  // P4-T11 keeps this clause, so "Confirm booking" still moves on when an
  // invitee never answers (§9). Deposits come after the venue accepted
  // (#20), so they end in a booked (confirmed) outing.
  test('the organizer can move a deposits outing on (final rules)', () {
    final status = walk(r'outings/o1/status').node!['.write'] as String;
    expect(
      status,
      contains(
        "(root.child('outings/' + \$oid + '/organizerId').val() === auth.uid "
        "&& data.val() === 'deposits' && newData.val() === 'confirmed')",
      ),
    );
  });

  // #28: the venue's payment policy, and the full-payment shares the
  // venue's app freezes when it accepts the booking.
  test('payment policy and the frozen full-payment shares', () {
    final policy = validate('venues/v1/paymentPolicy');
    for (final p in PaymentPolicy.values) {
      expect(policy, contains(p.name));
    }
    final prepay = walk('outings/o1/prepay').node!['.write'] as String;
    expect(prepay, contains("venueManagers/"));
    expect(prepay, contains("/status').val() === 'pendingVenue'"));
    expect(validate('outings/o1/prepay/u1'), contains('newData.isNumber()'));
    // A new outing can't bring its own shares, and a frozen pre-order
    // can't change while the shares are being paid.
    expect(
      walk('outings/o1').node!['.write'],
      contains("!newData.child('prepay').exists()"),
    );
    expect(
      walk('outings/o1/orders/u1').node!['.write'],
      contains("/prepay/' + \$uid).exists())"),
    );
  });

  // #20: nobody pays before the venue accepts. Planning only reaches the
  // booking request; the venue's manager opens the deposits.
  test('deposits open only when the venue accepts the booking', () {
    final status = walk(r'outings/o1/status').node!['.write'] as String;
    expect(
      status,
      contains(
        "data.val() === 'pendingVenue' && (newData.val() === 'deposits' || "
        "newData.val() === 'confirmed' || newData.val() === 'rejected'))",
      ),
    );
    expect(
      status,
      isNot(
        contains(
          "newData.val() === 'deposits' || newData.val() === 'pendingVenue'",
        ),
      ),
    );
    expect(
      status,
      isNot(
        contains(
          "data.val() === 'deposits' && newData.val() === 'pendingVenue'",
        ),
      ),
    );
    expect(
      status,
      contains("data.val() === 'order' && newData.val() === 'pendingVenue')"),
    );
    final create = walk(r'outings/o1').node!['.write'] as String;
    expect(
      create,
      isNot(contains("newData.child('status').val() === 'deposits'")),
    );
  });

  test('order quantities in the rules match Outing.maxQuantity', () {
    for (final path in [
      r'outings/o1/orders/u1/dish',
      r'outings/o1/sharedOrders/u1/dish',
    ]) {
      expect(
        validate(path),
        contains('newData.val() <= ${Outing.maxQuantity}'),
        reason: path,
      );
    }
  });

  test('the organizer can invite while the outing is rejected', () {
    // The Edit sheet offers inviting in every status but cancelled, and a
    // rejected outing is one the organizer is expected to change.
    final rule = walk(r'outings/o1/members/u1').node!['.write'] as String;
    for (final status in [
      'vote',
      'order',
      'deposits',
      'pendingVenue',
      'rejected',
      'confirmed',
    ]) {
      expect(rule, contains("'/status').val() === '$status'"), reason: status);
    }
  });

  test('outing names are 1-60 characters, like the Name field', () {
    expect(validate(r'outings/o1/name'), contains('length <= 60'));
  });

  test('the username pattern matches UsersApi.usernamePattern', () {
    final rule = validate(r'usernames/sara');
    final pattern = RegExp(r'matches\(/(.+?)/\)').firstMatch(rule)!.group(1)!;
    expect(pattern, UsersApi.usernamePattern.pattern);
  });

  test('a username can be claimed only once, and only for yourself', () {
    final write = walk('usernames/sara').node!['.write'] as String;
    expect(write, contains('!data.exists()'));
    expect(write, contains('newData.val() === auth.uid'));
    expect(validate('users/u1/username'), contains("'usernames/'"));
  });

  test('friend requests are only ever deleted by the app', () {
    final write = walk('friendRequests/u2/u1').node!['.write'] as String;
    expect(write, contains('!newData.exists()'));
  });

  test('mobiles: Egyptian format, read by venues the member booked (#31)', () {
    final phone = walk('users/u1/phone').node!;
    expect(phone['.validate'], contains(AppUser.mobilePattern.pattern));
    expect(phone['.read'], contains("root.child('venueGuests/'"));

    // Only the venue's manager may grant it, and only for a member of an
    // outing at that venue.
    final guest = walk('venueGuests/cafe-nile/u1');
    expect(guest.writable, isTrue);
    expect(
      guest.node!['.write'],
      contains(r"root.child('venueManagers/' + $venueId).val() === auth.uid"),
    );
    expect(guest.node!['.validate'], contains("'/members/' + \$uid"));
    expect(
      guest.node!['.validate'],
      contains("'/venueId').val() === \$venueId"),
    );
    // Only someone who accepted the invite (or the organizer), and only
    // once the venue accepted the booking: a manager can't get a mobile
    // by making up an outing at their venue.
    expect(guest.node!['.validate'], contains("'/joined/' + \$uid).val()"));
    expect(guest.node!['.validate'], contains("'/declined/' + \$uid"));
    const accepted = '/^(deposits|confirmed|billClosed)\$/';
    expect(guest.node!['.validate'], contains(accepted));
    // The mobile stops being readable once that booking is over, or when
    // the member said no.
    expect(phone['.read'], contains(accepted));
    expect(phone['.read'], contains("'/declined/' + \$uid"));
  });
}
