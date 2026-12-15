import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../models/json.dart';
import '../models/models.dart';

/// Things kept on the phone so the app still shows them offline (Lecture 6).
///
/// One Hive box, `cache`, whose values are JSON strings: no TypeAdapters
/// and no generated code. It is opened in `main()`, in live mode only (the
/// demo has nothing to cache).
///
/// It keeps the venues list (with menus) from the last successful load, so
/// Explore still shows places in airplane mode, and the cart drafts: an
/// order changed on the menu but not confirmed yet, one per user and
/// outing.
class LocalCache {
  LocalCache(this._box);

  final Box<String> _box;

  static const boxName = 'cache';
  static const _venuesKey = 'venues';

  /// Sets Hive up in the app's documents folder and opens the box.
  static Future<LocalCache> open() async {
    await Hive.initFlutter();
    return openBox();
  }

  /// Opens the box in the folder Hive was set up in. Tests call
  /// `Hive.init(tempDir)` first.
  static Future<LocalCache> openBox() async =>
      LocalCache(await Hive.openBox<String>(boxName));

  /// Keeps [venues] (each with its menu) and when they were saved.
  Future<void> saveVenues(List<Venue> venues, {DateTime? now}) {
    final savedAt = now ?? DateTime.now();
    return _box.put(
      _venuesKey,
      jsonEncode({
        'savedAt': savedAt.millisecondsSinceEpoch,
        'venues': [
          for (final v in venues) {'id': v.id, ...v.toFullJson()},
        ],
      }),
    );
  }

  /// The venues kept by [saveVenues] and when they were saved, or null
  /// when there are none (or what is kept can't be read).
  ({DateTime savedAt, List<Venue> venues})? loadVenues() {
    final text = _box.get(_venuesKey);
    if (text == null) return null;
    try {
      final json = jsonMap(jsonDecode(text));
      return (
        savedAt: DateTime.fromMillisecondsSinceEpoch(json['savedAt'] as int),
        venues: [
          for (final v in json['venues'] as List)
            Venue.fromFullJson(jsonMap(v)['id'] as String, jsonMap(v)),
        ],
      );
    } catch (e) {
      // Written by an older version or damaged: start again without it.
      debugPrint('Ignoring the cached venues: $e');
      return null;
    }
  }

  static String _draftKey(String uid, String outingId) =>
      'draft/$uid/$outingId';

  /// Keeps [uid]'s unconfirmed order for [outingId]: dish id → quantity,
  /// for themselves ([own]) and to share ([shared]), and who each shared
  /// dish is for when it isn't the whole table ([sharedWith]).
  Future<void> saveDraft(
    String uid,
    String outingId,
    Map<String, int> own,
    Map<String, int> shared, [
    Map<String, Set<String>> sharedWith = const {},
  ]) => _box.put(
    _draftKey(uid, outingId),
    jsonEncode({
      'own': own,
      'shared': shared,
      'sharedWith': {
        for (final e in sharedWith.entries) e.key: e.value.toList(),
      },
    }),
  );

  /// The draft kept by [saveDraft], or null when there is none (or it
  /// can't be read).
  ({
    Map<String, int> own,
    Map<String, int> shared,
    Map<String, Set<String>> sharedWith,
  })?
  loadDraft(String uid, String outingId) {
    final text = _box.get(_draftKey(uid, outingId));
    if (text == null) return null;
    try {
      final json = jsonMap(jsonDecode(text));
      Map<String, int> lines(Object? map) => {
        for (final e in jsonMap(map).entries) e.key: e.value as int,
      };
      return (
        own: lines(json['own']),
        shared: lines(json['shared']),
        sharedWith: {
          for (final e in jsonMap(json['sharedWith']).entries)
            e.key: {for (final id in e.value as List) '$id'},
        },
      );
    } catch (e) {
      debugPrint('Ignoring the cart draft: $e');
      return null;
    }
  }

  /// Forgets the draft (the order was confirmed).
  Future<void> clearDraft(String uid, String outingId) =>
      _box.delete(_draftKey(uid, outingId));
}
