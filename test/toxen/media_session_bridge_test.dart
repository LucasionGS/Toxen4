import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/media_session_bridge.dart";
import "package:toxen/toxen/platform/media_session.dart";
import "package:toxen/toxen/platform/web/opfs_song_storage.dart";
import "package:toxen/toxen/platform/web/opfs_tree.dart";
import "package:toxen/toxen/song.dart";

/// A player that records what the bridge asked of it.
class _FakePlayer extends ChangeNotifier implements MediaSessionPlayer {
  final calls = <String>[];

  @override
  Song? current;

  @override
  bool isPlaying = false;

  @override
  Duration duration = Duration.zero;

  @override
  final ValueNotifier<Duration> position = ValueNotifier(Duration.zero);

  @override
  double playbackRate = 1;

  @override
  bool shuffle = false;

  @override
  bool repeat = false;

  @override
  bool isDucked = false;

  /// Sets the playing song and notifies, as `MusicPlayerController` does.
  void playing(Song song, {Duration length = const Duration(minutes: 3)}) {
    current = song;
    duration = length;
    isPlaying = true;
    position.value = Duration.zero;
    notifyListeners();
  }

  @override
  Future<void> toggle() async {
    calls.add("toggle");
    isPlaying = !isPlaying;
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    calls.add("pause");
    isPlaying = false;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration target) async {
    calls.add("seek ${target.inSeconds}");
    position.value = target;
  }

  @override
  Future<void> playNext() async => calls.add("next");

  @override
  Future<void> playPrev() async => calls.add("previous");
}

/// A session that records the updates and lets the test send commands.
class _FakeSession implements MediaSession {
  _FakeSession({this.positionRefreshInterval, this.grantsFocus = true});

  @override
  final Duration? positionRefreshInterval;

  final bool grantsFocus;

  /// Holds [start] until completed, to stand in for a slow session bus.
  Completer<void>? startGate;
  var isDisposed = false;
  final nowPlaying = <NowPlaying?>[];
  final playback = <MediaPlaybackState>[];
  var focusRequests = 0;
  var isStarted = false;
  final commandController = StreamController<MediaCommand>.broadcast();
  final focusController = StreamController<AudioFocusEvent>.broadcast();

  @override
  bool get isAvailable => true;

  @override
  Stream<MediaCommand> get commands => commandController.stream;

  @override
  Stream<AudioFocusEvent> get focusEvents => focusController.stream;

  @override
  Future<void> start() async {
    await startGate?.future;
    isStarted = true;
  }

  /// What `audio_session` sends for an iOS interruption: every begin is
  /// `unknown`, and only an end that says "should resume" (a finished call)
  /// is `pause`.
  void iosInterruption({required bool shouldResume}) {
    focusController
      ..add(AudioFocusEvent.unknownBegin)
      ..add(
        shouldResume ? AudioFocusEvent.pauseEnd : AudioFocusEvent.unknownEnd,
      );
  }

  /// What `audio_session` sends when, on Android, a notification sound ducks
  /// Toxen and then another music app takes focus for good. No end follows.
  void androidDuckThenLoss() {
    focusController
      ..add(AudioFocusEvent.duckBegin)
      ..add(AudioFocusEvent.unknownBegin);
  }

  @override
  Future<void> setNowPlaying(NowPlaying? item) async => nowPlaying.add(item);

  @override
  Future<void> setPlayback(MediaPlaybackState state) async =>
      playback.add(state);

  @override
  Future<bool> requestFocus() async {
    focusRequests++;
    return grantsFocus;
  }

  @override
  Future<void> dispose() async {
    isDisposed = true;
    await commandController.close();
    await focusController.close();
  }
}

Song _song(String uid, {String? title, String? artist, String? album}) =>
    Song(uid: uid)
      ..title = title
      ..artist = artist
      ..album = album;

void main() {
  late _FakePlayer player;
  late _FakeSession session;
  late MediaSessionBridge bridge;
  late DateTime now;

  Future<void> startBridge({Duration? refresh, bool grantsFocus = true}) async {
    player = _FakePlayer();
    session = _FakeSession(
      positionRefreshInterval: refresh,
      grantsFocus: grantsFocus,
    );
    now = DateTime(2026, 12, 5, 12);
    bridge = MediaSessionBridge(
      player: player,
      session: session,
      artwork: (song) => Uri.file("/art/${song.uid}.png"),
      clock: () => now,
    );
    await bridge.start();
  }

  /// Lets the bridge's unawaited calls finish.
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  tearDown(() => bridge.dispose());

  group("player to session", () {
    test("starts with an idle state and no song", () async {
      await startBridge();
      expect(session.isStarted, isTrue);
      expect(session.nowPlaying, isEmpty);
      expect(session.playback, hasLength(1));
      expect(session.playback.single.hasSong, isFalse);
      expect(session.playback.single.isPlaying, isFalse);
    });

    test("sends metadata once per song, with fallbacks", () async {
      await startBridge();
      player.playing(_song("a", title: "Song A", artist: "Ion", album: "X"));
      player.notifyListeners();
      player.playing(_song("b"));
      await settle();

      expect(session.nowPlaying, hasLength(2));
      final first = session.nowPlaying[0]!;
      expect(first.id, "a");
      expect(first.title, "Song A");
      expect(first.artist, "Ion");
      expect(first.album, "X");
      expect(first.duration, const Duration(minutes: 3));
      expect(first.artwork, Uri.file("/art/a.png"));
      final second = session.nowPlaying[1]!;
      expect(second.title, "Unknown Title");
      expect(second.artist, "Unknown Artist");
    });

    test(
      "sends fetched artwork once it arrives, fetching once per song",
      () async {
        player = _FakePlayer();
        session = _FakeSession(
          positionRefreshInterval: null,
          grantsFocus: true,
        );
        now = DateTime(2026, 12, 5, 12);
        final pending = <String, Completer<Uri?>>{};
        final fetched = <String>[];
        bridge = MediaSessionBridge(
          player: player,
          session: session,
          artwork: (song) => null,
          fetchArtwork: (song) {
            fetched.add(song.uid);
            return (pending[song.uid] = Completer<Uri?>()).future;
          },
          clock: () => now,
        );
        await bridge.start();

        player.playing(_song("a"));
        player.notifyListeners();
        await settle();
        expect(session.nowPlaying.single!.artwork, isNull);

        pending["a"]!.complete(Uri.file("/cache/a.jpg"));
        await settle();
        expect(session.nowPlaying, hasLength(2));
        expect(session.nowPlaying.last!.artwork, Uri.file("/cache/a.jpg"));

        // Later changes keep the artwork and don't fetch again
        player.notifyListeners();
        await settle();
        expect(session.nowPlaying, hasLength(2));
        expect(fetched, ["a"]);
      },
    );

    test("drops fetched artwork of a song that no longer plays", () async {
      player = _FakePlayer();
      session = _FakeSession(positionRefreshInterval: null, grantsFocus: true);
      now = DateTime(2026, 12, 5, 12);
      final pending = <String, Completer<Uri?>>{};
      bridge = MediaSessionBridge(
        player: player,
        session: session,
        artwork: (song) => null,
        fetchArtwork: (song) => (pending[song.uid] = Completer<Uri?>()).future,
        clock: () => now,
      );
      await bridge.start();

      player.playing(_song("a"));
      await settle();
      player.playing(_song("b"));
      await settle();
      pending["a"]!.complete(Uri.file("/cache/a.jpg"));
      pending["b"]!.completeError(StateError("offline"));
      await settle();

      expect(session.nowPlaying.map((item) => item!.id), ["a", "b"]);
      expect(session.nowPlaying.every((item) => item!.artwork == null), isTrue);
    });

    test("sends the state on play, pause, shuffle and repeat only", () async {
      await startBridge();
      player.playing(_song("a"));
      final afterPlay = session.playback.length;
      expect(session.playback.last.isPlaying, isTrue);

      // A plain rebuild with nothing changed sends nothing
      player.notifyListeners();
      expect(session.playback, hasLength(afterPlay));

      player.isPlaying = false;
      player.notifyListeners();
      expect(session.playback.last.isPlaying, isFalse);

      player.shuffle = true;
      player.notifyListeners();
      expect(session.playback.last.shuffle, isTrue);

      player.repeat = true;
      player.notifyListeners();
      expect(session.playback.last.repeat, isTrue);
      expect(session.playback, hasLength(afterPlay + 3));
    });

    test("doesn't send position ticks, but sends jumps", () async {
      await startBridge();
      player.playing(_song("a"));
      final sent = session.playback.length;

      // Normal progress: the OS extrapolates it
      for (var second = 1; second <= 5; second++) {
        now = now.add(const Duration(seconds: 1));
        player.position.value = Duration(seconds: second);
      }
      expect(session.playback, hasLength(sent));

      // A seek to 2:00
      now = now.add(const Duration(milliseconds: 100));
      player.position.value = const Duration(minutes: 2);
      expect(session.playback, hasLength(sent + 1));
      expect(session.playback.last.position, const Duration(minutes: 2));
      expect(session.playback.last.updatedAt, now);
    });

    test("refreshes the position where the OS can't extrapolate", () async {
      await startBridge(refresh: const Duration(seconds: 1));
      player.playing(_song("a"));
      final sent = session.playback.length;
      now = now.add(const Duration(milliseconds: 500));
      player.position.value = const Duration(milliseconds: 500);
      expect(session.playback, hasLength(sent));
      now = now.add(const Duration(milliseconds: 600));
      player.position.value = const Duration(milliseconds: 1100);
      expect(session.playback, hasLength(sent + 1));
      expect(
        session.playback.last.position,
        const Duration(milliseconds: 1100),
      );
    });

    test("asks for focus when playback starts", () async {
      await startBridge();
      player.playing(_song("a"));
      await settle();
      expect(session.focusRequests, 1);
      player.notifyListeners();
      await settle();
      expect(session.focusRequests, 1);
    });

    test("a slow start disposed meanwhile removes the session", () async {
      player = _FakePlayer();
      session = _FakeSession()..startGate = Completer<void>();
      bridge = MediaSessionBridge(player: player, session: session);
      final starting = bridge.start();
      await bridge.dispose();
      session.startGate!.complete();
      await starting;
      expect(session.isDisposed, isTrue);
      expect(session.playback, isEmpty);
      player.playing(_song("a"));
      await settle();
      expect(session.focusRequests, 0);
    });

    test("pauses when focus is refused", () async {
      await startBridge(grantsFocus: false);
      player.playing(_song("a"));
      await settle();
      expect(player.calls, ["pause"]);
      expect(player.isPlaying, isFalse);
    });
  });

  group("session to player", () {
    test("maps the transport commands", () async {
      await startBridge();
      player.playing(_song("a"));
      final commands = [
        const MediaCommand(MediaAction.pause),
        const MediaCommand(MediaAction.play),
        const MediaCommand(MediaAction.toggle),
        const MediaCommand(MediaAction.next),
        const MediaCommand(MediaAction.previous),
        const MediaCommand(MediaAction.seek, position: Duration(seconds: 42)),
      ];
      for (final command in commands) {
        session.commandController.add(command);
        await settle();
      }
      expect(player.calls, [
        "pause",
        "toggle",
        "toggle",
        "next",
        "previous",
        "seek 42",
      ]);
    });

    test("play with no song plays the next one", () async {
      await startBridge();
      bridge.handleCommand(const MediaCommand(MediaAction.play));
      bridge.handleCommand(const MediaCommand(MediaAction.toggle));
      await settle();
      expect(player.calls, ["next", "next"]);
    });

    test("play while playing and pause while paused do nothing", () async {
      await startBridge();
      player.playing(_song("a"));
      bridge.handleCommand(const MediaCommand(MediaAction.play));
      player.isPlaying = false;
      bridge.handleCommand(const MediaCommand(MediaAction.pause));
      bridge.handleCommand(const MediaCommand(MediaAction.stop));
      await settle();
      expect(player.calls, isEmpty);
    });

    test("clamps seeks to the song", () async {
      await startBridge();
      player.playing(_song("a"));
      bridge.handleCommand(
        const MediaCommand(MediaAction.seek, position: Duration(hours: 1)),
      );
      bridge.handleCommand(
        const MediaCommand(MediaAction.seek, position: Duration(seconds: -5)),
      );
      await settle();
      expect(player.calls, ["seek 180", "seek 0"]);
    });

    test("stop pauses and shows as stopped until playing again", () async {
      await startBridge();
      player.playing(_song("a"));
      bridge.handleCommand(const MediaCommand(MediaAction.stop));
      await settle();
      expect(player.calls, ["pause"]);
      expect(session.playback.last.isPlaying, isFalse);
      expect(session.playback.last.hasSong, isTrue);
      expect(session.playback.last.isStopped, isTrue);

      // Seeking while stopped stays stopped
      now = now.add(const Duration(seconds: 1));
      player.position.value = const Duration(minutes: 1);
      expect(session.playback.last.isStopped, isTrue);

      player.playing(_song("b"));
      expect(session.playback.last.isPlaying, isTrue);
      expect(session.playback.last.isStopped, isFalse);
    });

    test("stop while paused shows as stopped right away", () async {
      await startBridge();
      player.playing(_song("a"));
      player.isPlaying = false;
      player.notifyListeners();
      final sent = session.playback.length;
      bridge.handleCommand(const MediaCommand(MediaAction.stop));
      expect(player.calls, isEmpty);
      expect(session.playback, hasLength(sent + 1));
      expect(session.playback.last.isStopped, isTrue);
    });

    test("sets shuffle and repeat", () async {
      await startBridge();
      bridge.handleCommand(
        const MediaCommand(MediaAction.shuffle, isEnabled: true),
      );
      bridge.handleCommand(
        const MediaCommand(MediaAction.repeat, isEnabled: true),
      );
      expect(player.shuffle, isTrue);
      expect(player.repeat, isTrue);
    });
  });

  group("audio focus", () {
    test("ducks and unducks", () async {
      await startBridge();
      player.playing(_song("a"));
      bridge.handleFocusEvent(AudioFocusEvent.duckBegin);
      expect(player.isDucked, isTrue);
      bridge.handleFocusEvent(AudioFocusEvent.duckEnd);
      expect(player.isDucked, isFalse);
      expect(player.calls, isEmpty);
    });

    test("pauses for a call and resumes after it", () async {
      await startBridge();
      player.playing(_song("a"));
      bridge.handleFocusEvent(AudioFocusEvent.pauseBegin);
      await settle();
      expect(player.isPlaying, isFalse);
      bridge.handleFocusEvent(AudioFocusEvent.pauseEnd);
      await settle();
      expect(player.calls, ["pause", "toggle"]);
      expect(player.isPlaying, isTrue);
    });

    test("doesn't resume what the user had paused", () async {
      await startBridge();
      player.playing(_song("a"));
      player.isPlaying = false;
      player.notifyListeners();
      bridge.handleFocusEvent(AudioFocusEvent.pauseBegin);
      bridge.handleFocusEvent(AudioFocusEvent.pauseEnd);
      await settle();
      expect(player.calls, isEmpty);
    });

    test("doesn't resume after an open-ended interruption", () async {
      await startBridge();
      player.playing(_song("a"));
      bridge.handleFocusEvent(AudioFocusEvent.unknownBegin);
      await settle();
      bridge.handleFocusEvent(AudioFocusEvent.unknownEnd);
      bridge.handleFocusEvent(AudioFocusEvent.pauseEnd);
      await settle();
      expect(player.calls, ["pause"]);
    });

    test("doesn't resume when the user played during the call", () async {
      await startBridge();
      player.playing(_song("a"));
      bridge.handleFocusEvent(AudioFocusEvent.pauseBegin);
      await settle();
      player.playing(_song("b"));
      player.isPlaying = false;
      player.notifyListeners();
      bridge.handleFocusEvent(AudioFocusEvent.pauseEnd);
      await settle();
      expect(player.calls, ["pause"]);
    });

    test("pauses when headphones are unplugged", () async {
      await startBridge();
      player.playing(_song("a"));
      player.isDucked = true;
      session.focusController.add(AudioFocusEvent.becomingNoisy);
      await settle();
      expect(player.calls, ["pause"]);
      expect(player.isDucked, isFalse);
    });

    test("iOS: resumes after a call", () async {
      await startBridge();
      player.playing(_song("a"));
      session.iosInterruption(shouldResume: true);
      await settle();
      await settle();
      expect(player.calls, ["pause", "toggle"]);
      expect(player.isPlaying, isTrue);
    });

    test("iOS: stays paused when the end doesn't say resume", () async {
      await startBridge();
      player.playing(_song("a"));
      session.iosInterruption(shouldResume: false);
      await settle();
      await settle();
      expect(player.calls, ["pause"]);
    });

    test("iOS: playing during the interruption cancels the resume", () async {
      await startBridge();
      player.playing(_song("a"));
      session.focusController.add(AudioFocusEvent.unknownBegin);
      await settle();
      player.playing(_song("a"));
      player.isPlaying = false;
      player.notifyListeners();
      session.focusController.add(AudioFocusEvent.pauseEnd);
      await settle();
      expect(player.calls, ["pause"]);
    });

    test("Android: a permanent loss while ducked pauses and unducks", () async {
      await startBridge();
      player.playing(_song("a"));
      session.androidDuckThenLoss();
      await settle();
      await settle();
      expect(player.calls, ["pause"]);
      expect(player.isPlaying, isFalse);
      expect(player.isDucked, isFalse);
    });

    test("a short loss while ducked unducks", () async {
      await startBridge();
      player.playing(_song("a"));
      bridge.handleFocusEvent(AudioFocusEvent.duckBegin);
      bridge.handleFocusEvent(AudioFocusEvent.pauseBegin);
      expect(player.isDucked, isFalse);
    });

    test("focus granted on play unducks", () async {
      await startBridge();
      player.playing(_song("a"));
      player.isPlaying = false;
      player.notifyListeners();
      player.isDucked = true;
      player.playing(_song("a"));
      await settle();
      expect(session.focusRequests, 2);
      expect(player.isDucked, isFalse);
    });
  });

  group("songBackgroundArtwork", () {
    test("names a song file by uid when its storage has no disk paths", () {
      final song =
          Song(
              uid: "abc",
              paths: SongPaths(dirname: "Song", background: "art/bg 1.png"),
            )
            ..storage = OpfsSongStorage(
              OpfsMemoryTree(),
              libraryPath: "opfs:library",
            );
      final uri = songBackgroundArtwork(song)!;
      expect(uri.scheme, SongFileUri.scheme);
      final location = SongFileUri.parse(uri)!;
      expect(location.uid, "abc");
      expect(location.relPath, "art/bg 1.png");
    });

    test("parse ignores other schemes", () {
      expect(SongFileUri.parse(Uri.file("/tmp/bg.png")), isNull);
    });
  });
}
