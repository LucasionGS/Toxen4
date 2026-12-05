@TestOn("browser")
library;

import "dart:async";
import "dart:js_interop";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/media_session.dart";
import "package:toxen/toxen/platform/web/web_media_session.dart";
import "package:web/web.dart" as web;

// Run with `flutter test --platform chrome test/web/`. The VM run skips it.
void main() {
  late WebMediaSession session;
  late List<MediaCommand> commands;
  late StreamSubscription<MediaCommand> subscription;
  final browser = web.window.navigator.mediaSession;
  final artworkReads = <Uri>[];

  setUp(() async {
    artworkReads.clear();
    session = WebMediaSession(
      readArtwork: (uri) async {
        artworkReads.add(uri);
        return Uint8List.fromList([0x89, 0x50, 0x4e, 0x47]);
      },
    );
    commands = [];
    subscription = session.commands.listen(commands.add);
    await session.start();
  });

  tearDown(() async {
    await subscription.cancel();
    await session.dispose();
  });

  MediaPlaybackState state({
    bool isPlaying = true,
    Duration position = const Duration(seconds: 30),
    DateTime? updatedAt,
    double speed = 1,
    bool isStopped = false,
  }) => MediaPlaybackState(
    hasSong: true,
    isPlaying: isPlaying,
    position: position,
    updatedAt: updatedAt ?? DateTime.now(),
    speed: speed,
    isStopped: isStopped,
  );

  const song = NowPlaying(
    id: "a",
    title: "Song",
    artist: "Artist",
    album: "Album",
    duration: Duration(minutes: 3),
  );

  test("is available in Chrome and has no audio focus", () async {
    expect(session.isAvailable, isTrue);
    expect(session.positionRefreshInterval, isNull);
    expect(await session.requestFocus(), isTrue);
  });

  test("shows metadata and playback state", () async {
    await session.setNowPlaying(song);
    await session.setPlayback(state());
    expect(browser.metadata?.title, "Song");
    expect(browser.metadata?.artist, "Artist");
    expect(browser.metadata?.album, "Album");
    expect(browser.playbackState, "playing");

    await session.setPlayback(state(isPlaying: false));
    expect(browser.playbackState, "paused");

    await session.setNowPlaying(null);
    expect(browser.metadata, isNull);
    expect(browser.playbackState, "none");
  });

  test("a stop leaves the controls until playback restarts", () async {
    await session.setNowPlaying(song);
    await session.setPlayback(state(isPlaying: false, isStopped: true));
    expect(browser.metadata, isNull);
    expect(browser.playbackState, "none");

    await session.setPlayback(state());
    expect(browser.metadata?.title, "Song");
    expect(browser.playbackState, "playing");
  });

  test("position state out of range doesn't throw", () async {
    await session.setNowPlaying(song);
    await session.setPlayback(
      state(position: const Duration(minutes: 5), speed: 0),
    );
    expect(browser.playbackState, "playing");
  });

  test("opfs artwork becomes a blob URL, revoked when replaced", () async {
    final first = Uri.parse("opfs:library/a/bg.png");
    await session.setNowPlaying(
      NowPlaying(id: "a", title: "A", artwork: first),
    );
    final url = session.artworkUrl;
    expect(url, startsWith("blob:"));
    expect(artworkReads, [first]);
    final artwork = browser.metadata!.artwork.toDart;
    expect(artwork.single.src, url);
    expect(artwork.single.type, "image/png");

    // Same artwork again (a length update): no second read
    await session.setNowPlaying(
      NowPlaying(id: "a", title: "A", artwork: first, duration: song.duration),
    );
    expect(artworkReads, hasLength(1));
    expect(session.artworkUrl, url);

    final remote = Uri.parse("https://example.com/cover.jpg");
    await session.setNowPlaying(
      NowPlaying(id: "b", title: "B", artwork: remote),
    );
    expect(session.artworkUrl, remote.toString());
    expect(artworkReads, hasLength(1));

    // The old blob URL no longer loads once revoked
    await expectLater(web.window.fetch(url!.toJS).toDart, throwsA(anything));
  });

  test("maps the browser actions to commands", () async {
    await session.setNowPlaying(song);
    final updatedAt = DateTime.now();
    await session.setPlayback(state(isPlaying: false, updatedAt: updatedAt));

    session.handleAction("play");
    session.handleAction("pause");
    session.handleAction("stop");
    session.handleAction("previoustrack");
    session.handleAction("nexttrack");
    session.handleAction("seekto", seekTime: 12.5);
    session.handleAction("seekto", seekTime: 999);
    session.handleAction("seekforward");
    session.handleAction("seekbackward", seekOffset: 40);
    session.handleAction("skipad");
    await Future<void>.delayed(Duration.zero);

    expect(commands.map((c) => c.action), [
      MediaAction.play,
      MediaAction.pause,
      MediaAction.stop,
      MediaAction.previous,
      MediaAction.next,
      MediaAction.seek,
      MediaAction.seek,
      MediaAction.seek,
      MediaAction.seek,
    ]);
    expect(commands[5].position, const Duration(milliseconds: 12500));
    expect(commands[6].position, const Duration(minutes: 3));
    expect(commands[7].position, const Duration(seconds: 40));
    expect(commands[8].position, Duration.zero);
  });

  test("extrapolates the position while playing", () async {
    final updatedAt = DateTime(2026, 1, 1, 12);
    await session.setNowPlaying(song);
    await session.setPlayback(state(updatedAt: updatedAt, speed: 2));
    expect(
      session.currentPosition(updatedAt.add(const Duration(seconds: 5))),
      const Duration(seconds: 40),
    );
  });
}
