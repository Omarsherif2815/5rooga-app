// Prints the Firebase console steps that set up the accounts for the
// end-to-end test in docs/live-checks.md ("Change #14: the whole workflow").
// It only prints: it never talks to Firebase, so nothing is created by
// running it.
//
// Run it twice:
//   dart run tool/test_accounts.dart
//     -> what to create first (the two members in the app, the manager in
//        Authentication).
//   dart run tool/test_accounts.dart <Café Nile manager uid> <Youssef uid>
//     -> the exact database entries for those uids.
import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  try {
    stdout.write(
      testAccountSteps(
        managerUid: args.isNotEmpty ? args[0] : null,
        youssefUid: args.length > 1 ? args[1] : null,
      ),
    );
  } on FormatException catch (e) {
    stderr.writeln(e.message);
    exitCode = 64;
  }
}

/// The steps as text. Without uids it explains how to get them.
String testAccountSteps({String? managerUid, String? youssefUid}) {
  final out = StringBuffer();
  out.writeln('''
1. Members (made in the app, so sign-up and usernames are tested too)
   Run the app with .env set, tap Create account and make:
     - Youssef  username youssef  email youssef@5rooga.test
     - Sara     username sara     email sara@5rooga.test
   Use a password of 6+ characters that you use nowhere else.
   If an account already exists, just sign in with it.

2. Café Nile manager (only the admin can make it)
   Firebase console -> Authentication -> Users -> Add user:
     email nile@5rooga.test, a password. Copy the new User UID.
   Skip this if Realtime Database -> Data already has
   venueManagers/cafe-nile (Café Nile has a manager already).
''');

  if (managerUid == null) {
    out.writeln('''
3. Copy the manager's uid and Youssef's uid (Authentication -> Users), then run:
     dart run tool/test_accounts.dart <manager uid> <Youssef uid>''');
    return out.toString();
  }

  _checkUid(managerUid, 'manager');
  if (youssefUid != null) _checkUid(youssefUid, 'Youssef');

  const encoder = JsonEncoder.withIndent('  ');
  final profile = {
    'name': 'Nile Manager',
    'role': 'venueManager',
    'venueId': 'cafe-nile',
  };
  out.writeln('''
3. Realtime Database -> Data. Add with + (one field at a time):
   users/$managerUid =
${_indent(encoder.convert(profile))}
   venueManagers/cafe-nile = "$managerUid"
''');

  if (youssefUid != null) {
    out.writeln('''
4. Points for paying online with points (only the backend or the console
   can write them): loyalty/$youssefUid/points = 240
''');
  }

  out.writeln('''
${youssefUid == null ? 4 : 5}. Working hours: sign in as nile@5rooga.test -> Venue -> Working hours.
   Every day should be open 12:00 PM - 1:00 AM (set it there if it is
   empty). Plan the test outing inside those hours (e.g. 8:00 PM).''');
  return out.toString();
}

void _checkUid(String uid, String who) {
  if (!RegExp(r'^[A-Za-z0-9]{10,128}$').hasMatch(uid)) {
    throw FormatException(
      '"$uid" does not look like a uid for $who. Copy the User UID column '
      'from Authentication -> Users.',
    );
  }
}

String _indent(String text) =>
    text.split('\n').map((line) => '   $line').join('\n');
