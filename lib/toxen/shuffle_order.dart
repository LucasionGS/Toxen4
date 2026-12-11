import "dart:math";

/// The order smart shuffle plays songs in: every song plays once per cycle
/// before any song repeats (`smartShuffle` setting, Toxen3 wish `TODO-06`).
///
/// Pure logic over song uids. The list the cycle runs over is passed to every
/// call, because it changes with the search, the active playlist and the
/// library. The order covers every song seen during the cycle and each call
/// reads the part of it that is in its list, so a search or a playlist that
/// narrows the list for a while doesn't make the songs outside it play
/// again. New songs are added at random places among the songs still to
/// play.
class ShuffleOrder {
  /// Creates an empty order that shuffles with [random].
  ShuffleOrder(Random random) : _random = random;

  final Random _random;

  // Songs still to play this cycle, in play order, and the same uids as a
  // set for the membership checks of large libraries
  var _remaining = <String>[];
  final _waiting = <String>{};
  final _played = <String>{};
  String? _last;

  /// The uids that play next, in order, at most [limit] of them, for the
  /// songs in [uids]. Only the rest of the current cycle is listed, except
  /// when it is used up: then the next cycle is started so its order shows.
  List<String> upcoming(List<String> uids, {int limit = 20}) {
    final songs = _reconcile(uids);
    return _remaining.where(songs.contains).take(limit).toList();
  }

  /// Takes the next uid out of the cycle over [uids] and counts it as
  /// played. `null` when [uids] is empty.
  String? next(List<String> uids) {
    final songs = _reconcile(uids);
    for (final uid in _remaining) {
      if (!songs.contains(uid)) continue;
      markPlayed(uid);
      return uid;
    }
    return null;
  }

  /// Counts [uid] as played in the current cycle, as for a song the user
  /// started by hand. It is also the song a new cycle never starts with.
  void markPlayed(String uid) {
    if (_waiting.remove(uid)) _remaining.remove(uid);
    _played.add(uid);
    _last = uid;
  }

  /// Forgets the cycle; the next call starts a new one.
  void reset() {
    _remaining.clear();
    _waiting.clear();
    _played.clear();
    _last = null;
  }

  /// Adds the songs of [uids] the cycle hasn't seen, and starts their next
  /// cycle when all of them have played. Returns [uids] as a set.
  Set<String> _reconcile(List<String> uids) {
    final songs = uids.toSet();
    _add([
      for (final uid in songs)
        if (!_played.contains(uid) && !_waiting.contains(uid)) uid,
    ]);
    if (songs.isNotEmpty && !songs.any(_waiting.contains)) {
      _played.removeAll(songs);
      _add(songs.toList());
      _keepLastFromRepeating(songs);
    }
    return songs;
  }

  /// Shuffles [added] into [_remaining] in one pass, keeping the order of
  /// the songs already there.
  void _add(List<String> added) {
    if (added.isEmpty) return;
    added.shuffle(_random);
    final merged = <String>[];
    var old = 0;
    var fresh = 0;
    while (old < _remaining.length || fresh < added.length) {
      final oldLeft = _remaining.length - old;
      final freshLeft = added.length - fresh;
      if (_random.nextInt(oldLeft + freshLeft) < oldLeft) {
        merged.add(_remaining[old++]);
      } else {
        merged.add(added[fresh++]);
      }
    }
    _remaining = merged;
    _waiting.addAll(added);
  }

  /// Swaps the first of [songs] in the order with another of them when it is
  /// the song that just played.
  void _keepLastFromRepeating(Set<String> songs) {
    if (songs.length < 2) return;
    final positions = [
      for (var i = 0; i < _remaining.length; i++)
        if (songs.contains(_remaining[i])) i,
    ];
    final first = positions.first;
    if (_remaining[first] != _last) return;
    final other = positions[1 + _random.nextInt(positions.length - 1)];
    _remaining[first] = _remaining[other];
    _remaining[other] = _last!;
  }
}
