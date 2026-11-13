import 'dart:math';

/// The 64 characters of a push id, in ASCII order so that ids sort by time.
const _pushChars =
    '-0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ_abcdefghijklmnopqrstuvwxyz';

/// Makes Firebase-style push ids on the phone, e.g. `-OBx3kQ9zT1aP0mWcLr7`.
///
/// An id is 20 characters: 8 for the time in milliseconds, then 12 random
/// ones. Ids made later sort after earlier ones, and two ids made in the
/// same millisecond still differ (the random part is counted up by one).
/// This lets the app pick an outing's id before anything is written.
class PushIdGenerator {
  PushIdGenerator({Random? random, int Function()? now})
    : _random = random ?? Random.secure(),
      _now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  final Random _random;
  final int Function() _now;

  var _lastTime = -1;
  final _lastRandom = List<int>.filled(12, 0);

  String next() {
    final now = _now();
    if (now == _lastTime) {
      // Same millisecond: add one to the previous random part.
      var i = 11;
      while (i >= 0 && _lastRandom[i] == 63) {
        _lastRandom[i] = 0;
        i--;
      }
      if (i >= 0) _lastRandom[i]++;
    } else {
      for (var i = 0; i < 12; i++) {
        _lastRandom[i] = _random.nextInt(64);
      }
    }
    _lastTime = now;

    final time = List<String>.filled(8, '');
    var t = now;
    for (var i = 7; i >= 0; i--) {
      time[i] = _pushChars[t % 64];
      t ~/= 64;
    }
    return time.join() + _lastRandom.map((i) => _pushChars[i]).join();
  }
}

final _generator = PushIdGenerator();

/// A new, unique, time-ordered id (see [PushIdGenerator]).
String newPushId() => _generator.next();
