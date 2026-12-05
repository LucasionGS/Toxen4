import "package:flutter/foundation.dart";

import "song.dart";

/// The play history that Previous and Next walk, and the manual queue
/// (Toxen3 `PlayQueue` and `Toxen.songQueue`, `QH-01`–`QH-06`).
///
/// Pure logic over [Song]s, compared by uid, with no audio or I/O, so its
/// rules are tested directly. Owned by [MusicPlayerController]. Notifies when
/// the queue changes; history moves don't notify.
class PlayQueue extends ChangeNotifier {
  final _history = <Song>[];
  int _historyIndex = 0;
  final _queue = <Song>[];

  //#region History

  /// Songs played, oldest first. Not persisted.
  List<Song> get history => List.unmodifiable(_history);

  /// Index of the current song in [history].
  int get historyIndex => _historyIndex;

  /// Adds [song] after the current position, dropping everything after it
  /// first. Adding the song that is already last does nothing (`QH-01`).
  void addToHistory(Song song) {
    if (_history.isNotEmpty && _historyIndex + 1 < _history.length) {
      _history.removeRange(_historyIndex + 1, _history.length);
    }
    if (_history.isNotEmpty && _history.last.uid == song.uid) return;
    _history.add(song);
    _historyIndex = _history.length - 1;
  }

  /// Steps forward and returns that song, or `null` at the end (`QH-02`).
  Song? historyForward() {
    if (_historyIndex >= _history.length - 1) return null;
    _historyIndex++;
    return _history[_historyIndex];
  }

  /// Steps back and returns that song, or `null` at the start (`PB-05`).
  Song? historyBack() {
    if (_historyIndex <= 0 || _history.isEmpty) return null;
    _historyIndex--;
    return _history[_historyIndex];
  }

  //#endregion

  //#region Queue

  /// Songs queued by the user, in the order they were added (`QH-03`).
  List<Song> get queue => List.unmodifiable(_queue);

  /// Whether [song] is queued.
  bool isQueued(Song song) => _indexInQueue(song) != -1;

  /// Adds [song] to the end of the queue. A queued song keeps its place.
  void enqueue(Song song) {
    if (isQueued(song)) return;
    _queue.add(song);
    notifyListeners();
  }

  /// Adds [songs] to the end of the queue, keeping what is queued (`B-07`).
  void enqueueAll(Iterable<Song> songs) {
    var changed = false;
    for (final song in songs) {
      if (isQueued(song)) continue;
      _queue.add(song);
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// Removes [song] from the queue.
  void remove(Song song) {
    final index = _indexInQueue(song);
    if (index == -1) return;
    _queue.removeAt(index);
    notifyListeners();
  }

  /// Moves the queued song at [oldIndex] to [newIndex], the index it has once
  /// it has left its old place (so the last place is `length - 1`).
  void move(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _queue.length) return;
    final target = newIndex.clamp(0, _queue.length - 1);
    if (target == oldIndex) return;
    _queue.insert(target, _queue.removeAt(oldIndex));
    notifyListeners();
  }

  /// Empties the queue.
  void clear() {
    if (_queue.isEmpty) return;
    _queue.clear();
    notifyListeners();
  }

  /// Removes [song] from the queue because it started playing (`B-06`): a
  /// queued song plays once and leaves the queue.
  void consume(Song song) => remove(song);

  /// Puts [song] in the place of the entries of [uid] in the queue and the
  /// history, or takes [uid] out of the queue when [song] is `null` (the
  /// library replaced the song's object, or the song left it). The history
  /// keeps a song that left.
  void replaceSong(String uid, Song? song) {
    if (song != null) {
      for (var i = 0; i < _history.length; i++) {
        if (_history[i].uid == uid) _history[i] = song;
      }
    }
    final index = _queue.indexWhere((queued) => queued.uid == uid);
    if (index == -1) return;
    if (song == null) {
      _queue.removeAt(index);
    } else {
      _queue[index] = song;
    }
    notifyListeners();
  }

  int _indexInQueue(Song song) =>
      _queue.indexWhere((queued) => queued.uid == song.uid);

  //#endregion
}

/// The songs Next, shuffle and repeat choose from (`QH-07`, `QH-08`): the
/// queue when it isn't empty, else the search results when a search is
/// active, else the active playlist's songs in its order, else the library.
///
/// Songs without media can't play, so they are left out of each list before
/// its turn is decided: a playlist of only such songs counts as empty.
List<Song> resolvePlayableSongs({
  required List<Song> queue,
  required List<Song> librarySongs,
  List<Song>? searchResults,
  List<Song>? playlistSongs,
}) {
  for (final songs in [queue, searchResults, playlistSongs, librarySongs]) {
    if (songs == null) continue;
    final playable = songs.where((song) => !song.isMissingMedia).toList();
    if (playable.isNotEmpty) return playable;
  }
  return const [];
}

/// The songs that play by themselves once the queue runs out, in order and
/// at most [limit] of them, as [MusicPlayerController.playNext] would pick
/// them: forward through [source] (the playable songs without the queue)
/// from the song that plays last before the switch, wrapping round to the
/// start.
///
/// That song is the last playable one of [queue], or [current] when none is
/// queued. It is never listed itself, so one lap ends before it. Empty when
/// [source] is empty; shuffle makes the order unknowable, so callers leave
/// it out then.
List<Song> predictAutoPlay({
  required List<Song> source,
  required List<Song> queue,
  required Song? current,
  int limit = 20,
}) {
  if (source.isEmpty || limit <= 0) return const [];
  // A queued song without media is skipped, never played
  final anchorUid =
      queue.reversed.where((song) => !song.isMissingMedia).firstOrNull?.uid ??
      current?.uid;
  final start = anchorUid == null
      ? -1
      : source.indexWhere((song) => song.uid == anchorUid);
  final upcoming = <Song>[];
  for (var step = 1; step <= source.length && upcoming.length < limit; step++) {
    final song = source[(start + step) % source.length];
    if (song.uid == anchorUid) break;
    upcoming.add(song);
  }
  return upcoming;
}
