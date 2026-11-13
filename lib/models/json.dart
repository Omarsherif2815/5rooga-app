/// Small helpers for reading and writing Realtime Database JSON.
///
/// The database has no lists or sets: lists are stored as maps keyed by id
/// (with a `position` to keep their order), and sets as `{id: true}`.
/// It also drops empty maps, so every reader treats a missing value as empty.
library;

/// [value] as a JSON object, or an empty map when it is missing.
Map<String, dynamic> jsonMap(Object? value) {
  if (value is! Map) return {};
  return value.map((key, v) => MapEntry('$key', v));
}

/// Reads a set stored as `{id: true}`.
Set<String> idSetFromJson(Object? value) => {
  for (final entry in jsonMap(value).entries)
    if (entry.value == true) entry.key,
};

/// Writes a set as `{id: true}`.
Map<String, bool> idSetToJson(Set<String> ids) => {
  for (final id in ids) id: true,
};

/// Reads `{key: text}`.
Map<String, String> stringMapFromJson(Object? value) => {
  for (final entry in jsonMap(value).entries) entry.key: '${entry.value}',
};

/// Reads `{memberId: {itemId: quantity}}`.
Map<String, Map<String, int>> countsFromJson(Object? value) => {
  for (final entry in jsonMap(value).entries)
    entry.key: {
      for (final line in jsonMap(entry.value).entries)
        line.key: (line.value as num).toInt(),
    },
};

/// The enum value called [name], or [fallback] if there is none.
T enumByName<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

/// The entries of a map stored by id, sorted by their `position`.
List<MapEntry<String, Map<String, dynamic>>> byPosition(Object? value) {
  final entries = [
    for (final entry in jsonMap(value).entries)
      MapEntry(entry.key, jsonMap(entry.value)),
  ];
  int position(MapEntry<String, Map<String, dynamic>> e) =>
      (e.value['position'] as num?)?.toInt() ?? 0;
  entries.sort((a, b) => position(a).compareTo(position(b)));
  return entries;
}
