import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/play_queue.dart";
import "package:toxen/toxen/song.dart";

Song _song(String uid, {bool hasMedia = true}) => Song(
  uid: uid,
  paths: SongPaths(media: hasMedia ? "$uid.mp3" : null),
);

List<String> _uids(List<Song> songs) => [for (final song in songs) song.uid];

void main() {
  group("history", () {
    test("adds in order and points at the newest song", () {
      final queue = PlayQueue();
      for (final uid in ["a", "b", "c"]) {
        queue.addToHistory(_song(uid));
      }
      expect(_uids(queue.history), ["a", "b", "c"]);
      expect(queue.historyIndex, 2);
    });

    test("the same song twice in a row is stored once", () {
      final queue = PlayQueue();
      queue.addToHistory(_song("a"));
      queue.addToHistory(_song("a"));
      expect(_uids(queue.history), ["a"]);
      expect(queue.historyIndex, 0);
    });

    test("back and forward walk the history and stop at its ends", () {
      final queue = PlayQueue();
      for (final uid in ["a", "b", "c"]) {
        queue.addToHistory(_song(uid));
      }
      expect(queue.historyForward(), isNull);
      expect(queue.historyBack()?.uid, "b");
      expect(queue.historyBack()?.uid, "a");
      expect(queue.historyBack(), isNull);
      expect(queue.historyIndex, 0);
      expect(queue.historyForward()?.uid, "b");
      expect(queue.historyForward()?.uid, "c");
      expect(queue.historyForward(), isNull);
    });

    test("an empty history has nothing to walk", () {
      final queue = PlayQueue();
      expect(queue.historyBack(), isNull);
      expect(queue.historyForward(), isNull);
    });

    test("a new song after stepping back drops the songs after it", () {
      final queue = PlayQueue();
      for (final uid in ["a", "b", "c"]) {
        queue.addToHistory(_song(uid));
      }
      queue.historyBack();
      queue.historyBack();
      queue.addToHistory(_song("d"));
      expect(_uids(queue.history), ["a", "d"]);
      expect(queue.historyIndex, 1);
      expect(queue.historyForward(), isNull);
    });

    test("re-adding the current song after stepping back keeps it once", () {
      final queue = PlayQueue();
      for (final uid in ["a", "b", "c"]) {
        queue.addToHistory(_song(uid));
      }
      queue.historyBack();
      queue.addToHistory(_song("b"));
      expect(_uids(queue.history), ["a", "b"]);
      expect(queue.historyIndex, 1);
    });

    test("history moves don't notify", () {
      final queue = PlayQueue();
      var notified = 0;
      queue.addListener(() => notified++);
      queue.addToHistory(_song("a"));
      queue.addToHistory(_song("b"));
      queue.historyBack();
      queue.historyForward();
      expect(notified, 0);
    });
  });

  group("queue", () {
    test("keeps insertion order and compares by uid", () {
      final queue = PlayQueue();
      queue.enqueue(_song("a"));
      queue.enqueue(_song("b"));
      queue.enqueue(_song("a"));
      expect(_uids(queue.queue), ["a", "b"]);
      expect(queue.isQueued(_song("b")), isTrue);
      expect(queue.isQueued(_song("c")), isFalse);
    });

    test("enqueueAll appends and keeps what is queued (B-07)", () {
      final queue = PlayQueue();
      queue.enqueue(_song("x"));
      var notified = 0;
      queue.addListener(() => notified++);
      queue.enqueueAll([_song("a"), _song("x"), _song("b")]);
      expect(_uids(queue.queue), ["x", "a", "b"]);
      expect(notified, 1);
    });

    test("a queued song leaves the queue once it plays (B-06)", () {
      final queue = PlayQueue();
      queue.enqueueAll([_song("a"), _song("b")]);
      queue.consume(_song("a"));
      expect(_uids(queue.queue), ["b"]);
      queue.consume(_song("c"));
      expect(_uids(queue.queue), ["b"]);
    });

    test("remove and clear notify only on change", () {
      final queue = PlayQueue();
      queue.enqueueAll([_song("a"), _song("b")]);
      var notified = 0;
      queue.addListener(() => notified++);
      queue.remove(_song("c"));
      expect(notified, 0);
      queue.remove(_song("a"));
      expect(_uids(queue.queue), ["b"]);
      queue.clear();
      queue.clear();
      expect(queue.queue, isEmpty);
      expect(notified, 2);
    });

    test("move puts a queued song at its new place and notifies", () {
      final queue = PlayQueue();
      queue.enqueueAll([_song("a"), _song("b"), _song("c")]);
      var notified = 0;
      queue.addListener(() => notified++);
      queue.move(0, 2);
      expect(_uids(queue.queue), ["b", "c", "a"]);
      queue.move(2, 0);
      expect(_uids(queue.queue), ["a", "b", "c"]);
      queue.move(1, 1);
      queue.move(5, 0);
      expect(_uids(queue.queue), ["a", "b", "c"]);
      expect(notified, 2);
    });

    test("the exposed lists can't be changed", () {
      final queue = PlayQueue();
      queue.enqueue(_song("a"));
      queue.addToHistory(_song("a"));
      expect(() => queue.queue.add(_song("b")), throwsUnsupportedError);
      expect(() => queue.history.add(_song("b")), throwsUnsupportedError);
    });
  });

  group("resolvePlayableSongs", () {
    final library = [_song("l1"), _song("l2")];
    final playlist = [_song("p1")];
    final search = [_song("s1")];
    final queued = [_song("q1")];

    test("queue first", () {
      final songs = resolvePlayableSongs(
        queue: queued,
        librarySongs: library,
        searchResults: search,
        playlistSongs: playlist,
      );
      expect(_uids(songs), ["q1"]);
    });

    test("then search results", () {
      final songs = resolvePlayableSongs(
        queue: const [],
        librarySongs: library,
        searchResults: search,
        playlistSongs: playlist,
      );
      expect(_uids(songs), ["s1"]);
    });

    test("then the active playlist", () {
      final songs = resolvePlayableSongs(
        queue: const [],
        librarySongs: library,
        searchResults: const [],
        playlistSongs: playlist,
      );
      expect(_uids(songs), ["p1"]);
    });

    test("then the library", () {
      final songs = resolvePlayableSongs(
        queue: const [],
        librarySongs: library,
      );
      expect(_uids(songs), ["l1", "l2"]);
    });

    test("songs without media are skipped", () {
      final songs = resolvePlayableSongs(
        queue: const [],
        librarySongs: [_song("l1"), _song("gone", hasMedia: false)],
        playlistSongs: [_song("p-gone", hasMedia: false)],
      );
      expect(_uids(songs), ["l1"]);
    });

    test("a song with a provider id plays without media", () {
      final streamed = _song("stream", hasMedia: false)
        ..provider = {"id": "abc"};
      final songs = resolvePlayableSongs(
        queue: const [],
        librarySongs: [streamed],
      );
      expect(_uids(songs), ["stream"]);
    });

    test("nothing playable gives an empty list", () {
      final songs = resolvePlayableSongs(
        queue: const [],
        librarySongs: [_song("gone", hasMedia: false)],
      );
      expect(songs, isEmpty);
    });
  });

  group("library replacements", () {
    test("a replaced song takes its place in the queue and history", () {
      final queue = PlayQueue();
      final old = _song("a");
      queue
        ..addToHistory(old)
        ..enqueueAll([_song("x"), old, _song("y")]);
      var notified = 0;
      queue.addListener(() => notified++);
      final fresh = _song("a");
      queue.replaceSong("a", fresh);
      expect(queue.queue[1], same(fresh));
      expect(queue.history.single, same(fresh));
      expect(notified, 1);

      queue.replaceSong("a", null);
      expect(_uids(queue.queue), ["x", "y"]);
      expect(queue.history.single, same(fresh));
    });
  });
  group("predictAutoPlay", () {
    final source = [
      for (final uid in ["a", "b", "c", "d"]) _song(uid),
    ];

    test("continues after the current song and wraps round to it", () {
      final upcoming = predictAutoPlay(
        source: source,
        queue: const [],
        current: source[1],
      );
      expect(_uids(upcoming), ["c", "d", "a"]);
    });

    test("continues after the last queued song when there is a queue", () {
      final upcoming = predictAutoPlay(
        source: source,
        queue: [_song("x"), _song("c")],
        current: source[0],
      );
      expect(_uids(upcoming), ["d", "a", "b"]);
    });

    test("skips queued songs without media when finding the last", () {
      final upcoming = predictAutoPlay(
        source: source,
        queue: [_song("b"), _song("x", hasMedia: false)],
        current: source[0],
      );
      expect(_uids(upcoming), ["c", "d", "a"]);
    });

    test("starts at the top when the anchor isn't in the source", () {
      final upcoming = predictAutoPlay(
        source: source,
        queue: [_song("x")],
        current: null,
      );
      expect(_uids(upcoming), ["a", "b", "c", "d"]);
    });

    test("stops at the limit and is empty without a source", () {
      expect(
        _uids(
          predictAutoPlay(
            source: source,
            queue: const [],
            current: null,
            limit: 2,
          ),
        ),
        ["a", "b"],
      );
      expect(
        predictAutoPlay(source: const [], queue: const [], current: null),
        isEmpty,
      );
    });
  });
}
