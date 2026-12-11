import "dart:math";

/// The order smart shuffle plays songs in: every song plays once per cycle
/// before any song repeats (`smartShuffle` setting, Toxen3 wish `TODO-06`).
///
/// Pure logic over song uids. The list the cycle runs over is passed to every
/// call, because it changes with the search, the active playlist and the
/// library; the order follows it ([upcoming] and [next] drop songs that left
/// and add new ones at random places among the songs still to play).
class ShuffleOrder {
  /// Creates an empty order that shuffles with [random].
  ShuffleOrder(Random random) : _random = random;

  final Random _random;
  final _remaining = <String>[];
  final _played = <String>{};
  String? _last;

  /// The uids that play next, in order, at most [limit] of them, for the
  /// songs in [uids]. Only the rest of the current cycle is listed, except
  /// when it is used up: then the next cycle is started so its order shows.
  List<String> upcoming(List<String> uids, {int limit = 20}) {
    _reconcile(uids);
    return _remaining.take(limit).toList();
  }

  /// Takes the next uid out of the cycle over [uids] and counts it as
  /// played. `null` when [uids] is empty.
  String? next(List<String> uids) {
    _reconcile(uids);
    if (_remaining.isEmpty) return null;
    final uid = _remaining.first;
    markPlayed(uid);
    return uid;
  }

  /// Counts [uid] as played in the current cycle, as for a song the user
  /// started by hand. It is also the song a new cycle never starts with.
  void markPlayed(String uid) {
    _remaining.remove(uid);
    _played.add(uid);
    _last = uid;
  }

  /// Forgets the cycle; the next call starts a new one.
  void reset() {
    _remaining.clear();
    _played.clear();
    _last = null;
  }

  void _reconcile(List<String> uids) {
    final songs = uids.toSet();
    _remaining.removeWhere((uid) => !songs.contains(uid));
    _played.retainAll(songs);
    for (final uid in songs) {
      if (_played.contains(uid) || _remaining.contains(uid)) continue;
      _remaining.insert(_random.nextInt(_remaining.length + 1), uid);
    }
    if (_remaining.isEmpty && songs.isNotEmpty) _startCycle(songs);
  }

  void _startCycle(Set<String> songs) {
    _played.clear();
    _remaining
      ..addAll(songs)
      ..shuffle(_random);
    if (_remaining.length > 1 && _remaining.first == _last) {
      final swapWith = 1 + _random.nextInt(_remaining.length - 1);
      final first = _remaining.first;
      _remaining[0] = _remaining[swapWith];
      _remaining[swapWith] = first;
    }
  }
}
