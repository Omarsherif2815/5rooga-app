import 'dart:convert';

/// The live stream of the Realtime Database (Server-Sent Events, Lecture 7).
///
/// Pure Dart, no Flutter or network: [parseEvents] turns the text lines of
/// an event stream into [DbEvent]s and [applyEvent] applies one event to a
/// JSON tree. `DbApi.events` feeds the lines; `watchPath` (phase 3) keeps
/// the tree.

/// The server says the token has expired: refresh it and connect again.
class AuthRevoked implements Exception {
  const AuthRevoked([this.message = 'auth_revoked']);

  final String message;

  @override
  String toString() => 'AuthRevoked: $message';
}

/// The rules no longer let this user read the path (e.g. they were removed
/// from the outing). Final: do not reconnect.
class DbReadDenied implements Exception {
  const DbReadDenied([this.message = 'cancel']);

  final String message;

  @override
  String toString() => 'DbReadDenied: $message';
}

/// The kinds of event a caller sees. `auth_revoked` and `cancel` are never
/// events: they end the stream with [AuthRevoked] or [DbReadDenied].
enum DbEventType { put, patch, keepAlive }

/// One change from the database.
///
/// [path] is relative to the watched path and starts with `/` (`/` is the
/// whole watched value). For a `put`, [data] replaces the value at [path].
/// For a `patch`, [data] is a map whose keys are relative paths (they may
/// contain `/`) and each one is set under [path]. A `null` value deletes.
class DbEvent {
  const DbEvent(this.type, {this.path = '/', this.data});

  /// Sent about every 30 seconds so the caller knows the line is alive.
  const DbEvent.keepAlive() : this(DbEventType.keepAlive);

  final DbEventType type;
  final String path;
  final Object? data;

  @override
  String toString() => 'DbEvent(${type.name}, $path, $data)';
}

/// Turns the lines of an event stream into [DbEvent]s.
///
/// Lines are `event: <name>` and `data: <text>`; a blank line ends the
/// event. `auth_revoked` ends the stream with [AuthRevoked] and `cancel`
/// with [DbReadDenied]. Unknown events and comment lines (`:`) are skipped.
Stream<DbEvent> parseEvents(Stream<String> lines) async* {
  String? name;
  final data = <String>[];

  await for (final line in lines) {
    if (line.isEmpty) {
      final event = _toEvent(name, data.join('\n'));
      name = null;
      data.clear();
      if (event != null) yield event;
      continue;
    }
    if (line.startsWith(':')) continue;

    final colon = line.indexOf(':');
    final field = colon == -1 ? line : line.substring(0, colon);
    var value = colon == -1 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) value = value.substring(1);

    if (field == 'event') {
      name = value;
    } else if (field == 'data') {
      data.add(value);
    }
  }
}

/// The event for one finished block, or null for one to skip. Throws for
/// `auth_revoked` and `cancel`.
DbEvent? _toEvent(String? name, String data) {
  switch (name) {
    case 'put' || 'patch':
      final body = jsonDecode(data) as Map<String, Object?>;
      return DbEvent(
        name == 'put' ? DbEventType.put : DbEventType.patch,
        path: body['path'] as String? ?? '/',
        data: body['data'],
      );
    case 'keep-alive':
      return const DbEvent.keepAlive();
    case 'auth_revoked':
      throw AuthRevoked(_message(data, 'auth_revoked'));
    case 'cancel':
      throw DbReadDenied(_message(data, 'cancel'));
    default:
      return null;
  }
}

/// The server sends `data: null` or a JSON string with a reason.
String _message(String data, String fallback) {
  try {
    final decoded = jsonDecode(data);
    return decoded is String ? decoded : fallback;
  } on FormatException {
    return data.isEmpty ? fallback : data;
  }
}

/// The tree after [event]. Does not change [tree]: the parts that change are
/// copied and the rest is shared. A node left empty disappears, as in the
/// database.
Object? applyEvent(Object? tree, DbEvent event) {
  switch (event.type) {
    case DbEventType.keepAlive:
      return tree;
    case DbEventType.put:
      return _setAt(tree, _segments(event.path), event.data);
    case DbEventType.patch:
      final changes = event.data;
      if (changes is! Map) return tree;
      final base = _segments(event.path);
      var result = tree;
      for (final entry in changes.entries) {
        final path = [...base, ..._segments('${entry.key}')];
        result = _setAt(result, path, entry.value);
      }
      return result;
  }
}

/// `/a/b/` → `[a, b]`; `/` → `[]`.
List<String> _segments(String path) =>
    path.split('/').where((part) => part.isNotEmpty).toList();

Object? _setAt(Object? node, List<String> path, Object? value) {
  if (path.isEmpty) return value;

  final copy = _asMap(node);
  final key = path.first;
  final child = _setAt(copy[key], path.sublist(1), value);
  if (child == null) {
    copy.remove(key);
  } else {
    copy[key] = child;
  }
  return copy.isEmpty ? null : copy;
}

/// A new map with the children of [node]. The database sends a list when
/// the keys are 0, 1, 2…; its indexes become keys. A plain value has no
/// children.
Map<String, Object?> _asMap(Object? node) {
  if (node is Map) {
    return {for (final entry in node.entries) '${entry.key}': entry.value};
  }
  if (node is List) {
    return {
      for (var i = 0; i < node.length; i++)
        if (node[i] != null) '$i': node[i],
    };
  }
  return {};
}
