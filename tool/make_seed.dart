// Writes the seed files from the fake venues, so the database starts with the
// same venues and menus the app shows today:
//
// - seed/venues.json: import at the `venues` node.
// - seed/menus.json: import at the `menus` node.
// - seed/database.json: both together, for an empty database only (importing
//   at the root replaces everything, users included).
//
// Run: dart run tool/make_seed.dart
// Then in the Firebase console: Realtime Database > select the node > ⋮ >
// Import JSON.
import 'dart:convert';
import 'dart:io';

import 'package:rooga/services/fake_data.dart';

void main() {
  final venues = FakeData.venues;
  final venuesJson = {for (final v in venues) v.id: v.toJson()};
  final menusJson = {
    for (final v in venues)
      if (v.hasMenu) v.id: v.menuToJson(),
  };
  write('seed/venues.json', venuesJson);
  write('seed/menus.json', menusJson);
  write('seed/database.json', {'venues': venuesJson, 'menus': menusJson});
  stdout.writeln(
    'Wrote seed/venues.json, seed/menus.json and seed/database.json '
    'with ${venues.length} venues.',
  );
}

void write(String path, Map<String, dynamic> json) {
  const encoder = JsonEncoder.withIndent('  ');
  File(path).writeAsStringSync('${encoder.convert(json)}\n');
}
