import "package:flutter/foundation.dart";

import "song.dart";

/// The play history that Previous and Next walk, and the manual queue
/// (Toxen3 `PlayQueue` and `Toxen.songQueue`, `QH-01`–`QH-06`).
///
/// Pure logic over [Song]s, compared by uid, with no audio or I/O, so its
/// rules are tested directly. Owned by [MusicPlayerController]. Notifies when
/// the queue changes; history moves don't notify.
class PlayQueue extends ChangeNotifier {
  //#region History

  /// Songs played, oldest first. Not persisted.
  List<Song> get history {
    // TODO(builder): unmodifiable view.
    throw UnimplementedError();
  }

  /// Index of the current song in [history].
  int get historyIndex {
    // TODO(builder): backing field.
    throw UnimplementedError();
  }

  /// Adds [song] after the current position, dropping everything after it
  /// first. Adding the song that is already last does nothing (`QH-01`).
  void addToHistory(Song song) {
    // TODO(builder): port PlayQueue.historyAdd.
    throw UnimplementedError();
  }

  /// Steps forward and returns that song, or `null` at the end (`QH-02`).
  Song? historyForward() {
    // TODO(builder): port PlayQueue.historyForward.
    throw UnimplementedError();
  }

  /// Steps back and returns that song, or `null` at the start (`PB-05`).
  Song? historyBack() {
    // TODO(builder): port PlayQueue.historyBack.
    throw UnimplementedError();
  }

  //#endregion

  //#region Queue

  /// Songs queued by the user, in the order they were added (`QH-03`).
  List<Song> get queue {
    // TODO(builder): unmodifiable view.
    throw UnimplementedError();
  }

  /// Whether [song] is queued.
  bool isQueued(Song song) {
    // TODO(builder): by uid.
    throw UnimplementedError();
  }

  /// Adds [song] to the end of the queue. A queued song keeps its place.
  void enqueue(Song song) {
    // TODO(builder): append if missing, notify.
    throw UnimplementedError();
  }

  /// Adds [songs] to the end of the queue, keeping what is queued (`B-07`).
  void enqueueAll(Iterable<Song> songs) {
    // TODO(builder): append each missing one, notify once.
    throw UnimplementedError();
  }

  /// Removes [song] from the queue.
  void remove(Song song) {
    // TODO(builder): remove by uid, notify.
    throw UnimplementedError();
  }

  /// Empties the queue.
  void clear() {
    // TODO(builder): clear, notify.
    throw UnimplementedError();
  }

  /// Removes [song] from the queue because it started playing (`B-06`): a
  /// queued song plays once and leaves the queue.
  void consume(Song song) {
    // TODO(builder): remove if queued, notify.
    throw UnimplementedError();
  }

  //#endregion
}

/// The songs Next, shuffle and repeat choose from (`QH-07`, `QH-08`): the
/// queue when it isn't empty, else the search results when a search is
/// active, else the active playlist's songs in its order, else the library.
List<Song> resolvePlayableSongs({
  required List<Song> queue,
  required List<Song> librarySongs,
  List<Song>? searchResults,
  List<Song>? playlistSongs,
}) {
  // TODO(builder): port Toxen.getPlayableSongs (ToxenApp.tsx:522); songs
  // without media are left out.
  throw UnimplementedError();
}
