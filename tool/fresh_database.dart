// Builds a fresh test database: the 6 venues with their menus and working
// hours, plus one manager account per venue. Use it to replace old test
// data (outings, friend codes, accounts from before usernames...).
//
// It only writes a local file; it never talks to Firebase.
//
// 1. Firebase console -> Authentication -> Users: delete the old test users,
//    then Add user once per venue (any password you use nowhere else):
//      nile@5rooga.test, sakia@5rooga.test, strike@5rooga.test,
//      padel@5rooga.test, locked@5rooga.test, puzzle@5rooga.test
// 2. Run with each venue's manager uid (the User UID column):
//      dart run tool/fresh_database.dart cafe-nile=<uid> sakia-rooftop=<uid>
//        strike-alley=<uid> smash-padel=<uid> locked-room=<uid>
//        puzzle-box=<uid>
// 3. Realtime Database -> Data -> the root -> ⋮ -> Import JSON ->
//    build/fresh_database.json. This REPLACES everything in the database.
// 4. Members sign up in the app (Create account), so usernames and the
//    people list are made the normal way.
import 'dart:convert';
import 'dart:io';

import 'package:rooga/services/fake_data.dart';

/// The email each venue's manager signs in with (made in step 1).
const managerEmails = {
  'cafe-nile': 'nile@5rooga.test',
  'sakia-rooftop': 'sakia@5rooga.test',
  'strike-alley': 'strike@5rooga.test',
  'smash-padel': 'padel@5rooga.test',
  'locked-room': 'locked@5rooga.test',
  'puzzle-box': 'puzzle@5rooga.test',
};

void main(List<String> args) {
  try {
    final managers = parseManagers(args);
    const path = 'build/fresh_database.json';
    Directory('build').createSync(recursive: true);
    File(path).writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(freshDatabase(managers))}\n',
    );
    stdout.writeln(
      'Wrote $path: ${FakeData.venues.length} venues, their menus and '
      '${managers.length} managers.\n'
      'Import it at the ROOT of the Realtime Database (it replaces '
      'everything), then sign up the members in the app.',
    );
  } on FormatException catch (e) {
    stderr.writeln(e.message);
    exitCode = 64;
  }
}

/// Reads `venueId=uid` arguments. Every venue needs a manager.
Map<String, String> parseManagers(List<String> args) {
  final managers = <String, String>{};
  for (final arg in args) {
    final parts = arg.split('=');
    if (parts.length != 2 || !managerEmails.containsKey(parts[0])) {
      throw FormatException(
        '"$arg" should be venueId=uid, with venueId one of: '
        '${managerEmails.keys.join(', ')}.',
      );
    }
    if (!RegExp(r'^[A-Za-z0-9]{10,128}$').hasMatch(parts[1])) {
      throw FormatException(
        '"${parts[1]}" does not look like a uid. Copy the User UID column '
        'from Authentication -> Users.',
      );
    }
    if (managers.containsValue(parts[1])) {
      throw FormatException(
        '${parts[1]} is used twice: each venue needs its own manager account.',
      );
    }
    managers[parts[0]] = parts[1];
  }
  final missing = managerEmails.keys.where((v) => !managers.containsKey(v));
  if (missing.isNotEmpty) {
    throw FormatException(
      'Every venue needs a manager. Missing: ${missing.join(', ')}.',
    );
  }
  return managers;
}

/// The whole database to import at the root.
Map<String, Object?> freshDatabase(Map<String, String> managers) {
  final venues = FakeData.venues;
  return {
    'venues': {for (final v in venues) v.id: v.toJson()},
    'menus': {
      for (final v in venues)
        if (v.hasMenu) v.id: v.menuToJson(),
    },
    'venueManagers': managers,
    'users': {
      for (final v in venues)
        managers[v.id]!: {
          'name': '${v.name} Manager',
          'email': managerEmails[v.id],
          'role': 'venueManager',
          'venueId': v.id,
        },
    },
  };
}
