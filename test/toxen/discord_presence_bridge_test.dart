import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/discord_presence_bridge.dart";
import "package:toxen/toxen/platform/discord_presence.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/toxen_exception.dart";

/// A player the test drives.
class _FakePlayer extends ChangeNotifier implements DiscordPresencePlayer {
  @override
  Song? current;

  @override
  bool isPlaying = false;

  @override
  Duration duration = Duration.zero;

  @override
  final ValueNotifier<Duration> position = ValueNotifier(Duration.zero);

  /// Starts [song] from the beginning, as `playSong` does once it loaded.
  void play(Song song, {Duration length = const Duration(minutes: 3)}) {
    current = song;
    duration = length;
    isPlaying = true;
    position.value = Duration.zero;
    notifyListeners();
  }

  void setPlaying(bool value) {
    isPlaying = value;
    notifyListeners();
  }
}

/// A presence that records the calls and fails on demand.
class _FakePresence implements DiscordPresence {
  final calls = <String>[];
  final activities = <PresenceActivity>[];
  var connectFailures = 0;
  var failNextSet = false;

  /// Held until completed, to keep a send in flight.
  Completer<void>? sendGate;

  @override
  bool get isAvailable => true;

  @override
  Future<void> connect(String applicationId) async {
    calls.add("connect $applicationId");
    if (connectFailures > 0) {
      connectFailures--;
      throw const DiscordException("Discord isn't running.");
    }
  }

  @override
  Future<void> setActivity(PresenceActivity activity) async {
    await sendGate?.future;
    if (failNextSet) {
      failNextSet = false;
      calls.add("set failed");
      throw const DiscordException("The pipe is closed.");
    }
    calls.add("set");
    activities.add(activity);
  }

  @override
  Future<void> disconnect() async => calls.add("disconnect");
}

Song _song({
  String uid = "a",
  String? title = "Title",
  String? artist = "Artist",
  String? source,
  String media = "a.mp3",
  Map<String, Object?>? provider,
}) =>
    Song(
        uid: uid,
        paths: SongPaths(media: media),
      )
      ..title = title
      ..artist = artist
      ..source = source
      ..provider = provider;

void main() {
  late _FakePlayer player;
  late _FakePresence presence;
  late DateTime now;
  late bool isEnabled;
  late bool isDetailed;
  late StreamController<String> settingChanges;
  late List<Duration> waits;
  late List<String> errors;
  late DiscordPresenceBridge bridge;

  setUp(() {
    player = _FakePlayer();
    presence = _FakePresence();
    now = DateTime.fromMillisecondsSinceEpoch(1_700_000_000_000, isUtc: true);
    isEnabled = true;
    isDetailed = true;
    settingChanges = StreamController<String>.broadcast();
    waits = [];
    errors = [];
    bridge = DiscordPresenceBridge(
      player: player,
      presence: presence,
      largeText: "Toxen 4.0.0",
      isEnabled: () => isEnabled,
      isDetailed: () => isDetailed,
      settingChanges: settingChanges.stream,
      seekSettleDelay: Duration.zero,
      clock: () => now,
      wait: (duration) async => waits.add(duration),
    );
    bridge.errors.listen(errors.add);
  });

  tearDown(() async {
    await bridge.dispose();
    await settingChanges.close();
  });

  Future<void> settle() => pumpEventQueue();

  group("activity", () {
    test("detailed audio song", () async {
      bridge.start();
      player.play(_song(source: "YouTube"));
      await settle();

      expect(presence.calls, [
        "connect ${DiscordPresenceBridge.applicationId}",
        "set",
      ]);
      final activity = presence.activities.single;
      expect(activity.kind, PresenceKind.listening);
      expect(activity.details, "Listening to Artist - Title");
      expect(activity.state, "From YouTube");
      expect(activity.startTimestamp, 1_700_000_000);
      expect(activity.largeImage, "toxen");
      expect(activity.largeText, "Toxen 4.0.0");
      expect(activity.buttonLabel, "Get Toxen");
      expect(activity.buttonUrl, "https://toxen.net");
      expect(DiscordPresenceBridge.applicationId, "647178364511191061");
    });

    test("paused shows the prefix and no timestamp", () async {
      bridge.start();
      player.play(_song());
      await settle();
      player.setPlaying(false);
      await settle();

      final activity = presence.activities.last;
      expect(activity.details, "(Paused) Listening to Artist - Title");
      expect(activity.startTimestamp, isNull);
      expect(activity.state, isNull);
    });

    test("video songs watch, provider songs never do", () async {
      bridge.start();
      player.play(_song(uid: "v", media: "clip.mp4"));
      await settle();
      expect(presence.activities.last.kind, PresenceKind.watching);
      expect(presence.activities.last.details, "Watching Artist - Title");

      player.play(_song(uid: "p", media: "clip.mp4", provider: {"id": "x"}));
      await settle();
      expect(presence.activities.last.kind, PresenceKind.listening);
    });

    test("the artist falls back to the first co-artist", () {
      final song = _song(artist: null)..coArtists = ["Someone"];
      player.play(song);
      expect(bridge.activityFor(song).details, "Listening to Someone - Title");
    });

    test("long lines are cut to Discord's limit with an ellipsis", () {
      final song = _song(title: "T" * 300, source: "S" * 200);
      player.play(song);
      final activity = bridge.activityFor(song);
      expect(activity.details.length, 128);
      expect(activity.details, endsWith("…"));
      expect(activity.state!.length, 128);
      expect(activity.state, endsWith("…"));

      final short = _song(source: "YouTube");
      expect(bridge.activityFor(short).state, "From YouTube");
    });

    test("not detailed shows only the generic line", () async {
      isDetailed = false;
      bridge.start();
      player.play(_song(source: "YouTube"));
      await settle();

      final activity = presence.activities.single;
      expect(activity.details, "Listening to a song");
      expect(activity.state, isNull);
      expect(activity.startTimestamp, isNull);
      expect(activity.buttonLabel, "Get Toxen");

      player.play(_song(uid: "v", media: "clip.mp4"));
      await settle();
      expect(presence.activities.last.details, "Watching a video");
    });
  });

  group("triggers", () {
    test("nothing is sent before a song plays", () async {
      bridge.start();
      await settle();
      expect(presence.calls, isEmpty);
    });

    test("a new song, play and pause each send once", () async {
      bridge.start();
      player.play(_song());
      await settle();
      player.setPlaying(false);
      await settle();
      player.setPlaying(true);
      await settle();
      player.play(_song(uid: "b", title: "Other"));
      await settle();

      expect(presence.activities, hasLength(4));
      expect(
        presence.calls.where((call) => call.startsWith("connect")),
        hasLength(1),
      );
    });

    test("the same activity is not sent twice on one connection", () async {
      isDetailed = false;
      bridge.start();
      player.play(_song());
      await settle();
      player.setPlaying(false);
      await settle();
      player.setPlaying(true);
      await settle();
      expect(presence.activities, hasLength(1));
    });

    test("unrelated player changes send nothing", () async {
      bridge.start();
      player.play(_song());
      await settle();
      player.notifyListeners();
      player.notifyListeners();
      await settle();
      expect(presence.activities, hasLength(1));
    });

    test("normal playback is not a seek, a jump is", () async {
      bridge.start();
      player.play(_song());
      await settle();

      for (var second = 1; second <= 10; second++) {
        now = now.add(const Duration(seconds: 1));
        player.position.value = Duration(seconds: second);
      }
      await settle();
      expect(presence.activities, hasLength(1));

      // Several drag steps count as one update
      now = now.add(const Duration(seconds: 1));
      player.position.value = const Duration(minutes: 1);
      player.position.value = const Duration(minutes: 2);
      await settle();
      expect(presence.activities, hasLength(2));
      expect(presence.activities.last.startTimestamp, 1_700_000_001 + 10 - 120);
    });

    test("updates during a send merge into one follow-up", () async {
      bridge.start();
      presence.sendGate = Completer<void>();
      player.play(_song());
      await settle();
      player.setPlaying(false);
      player.setPlaying(true);
      player.setPlaying(false);
      presence.sendGate!.complete();
      await settle();

      expect(presence.activities, hasLength(2));
      expect(presence.activities.last.details, startsWith("(Paused)"));
    });
  });

  group("settings", () {
    test("turning it off disconnects, turning it on connects again", () async {
      bridge.start();
      player.play(_song());
      await settle();

      isEnabled = false;
      settingChanges.add("discordPresence");
      await settle();
      expect(presence.calls.last, "disconnect");

      player.setPlaying(false);
      await settle();
      expect(presence.activities, hasLength(1));

      isEnabled = true;
      settingChanges.add("discordPresence");
      await settle();
      expect(presence.activities, hasLength(2));
      expect(
        presence.calls.where((call) => call.startsWith("connect")),
        hasLength(2),
      );
    });

    test("the detailed setting resends, other settings don't", () async {
      bridge.start();
      player.play(_song());
      await settle();
      settingChanges.add("volume");
      await settle();
      expect(presence.activities, hasLength(1));

      isDetailed = false;
      settingChanges.add("discordPresenceDetailed");
      await settle();
      expect(presence.activities.last.details, "Listening to a song");
    });

    test("disabled from the start never connects", () async {
      isEnabled = false;
      bridge.start();
      player.play(_song());
      await settle();
      expect(presence.calls, isEmpty);
    });
  });

  group("failure guard", () {
    test("waits for the song's length", () async {
      bridge.start();
      player.play(_song(), length: Duration.zero);
      await settle();
      expect(presence.activities, isEmpty);
      expect(waits, hasLength(DiscordPresenceBridge.maxWaitAttempts));
      expect(waits.first, DiscordPresenceBridge.waitInterval);
      expect(bridge.hasGivenUp, isFalse);

      player.setPlaying(false);
      player.duration = const Duration(minutes: 3);
      await settle();
      expect(presence.activities, hasLength(1));
    });

    test("gives up after five failed rounds, quietly", () async {
      presence.connectFailures = 100;
      bridge.start();
      for (var i = 0; i < 8; i++) {
        player.play(_song(uid: "s$i"));
        await settle();
      }

      expect(
        presence.calls.where((call) => call.startsWith("connect")),
        hasLength(DiscordPresenceBridge.maxFailedRounds),
      );
      expect(bridge.hasGivenUp, isTrue);
      expect(presence.activities, isEmpty);
      // Discord not running is not an error the user needs to see
      expect(errors, isEmpty);
    });

    test("a round that gets through resets the count", () async {
      presence.connectFailures = 4;
      bridge.start();
      for (var i = 0; i < 4; i++) {
        player.play(_song(uid: "f$i"));
        await settle();
      }
      expect(bridge.hasGivenUp, isFalse);

      player.play(_song(uid: "ok"));
      await settle();
      expect(presence.activities, hasLength(1));

      presence.connectFailures = 4;
      presence.calls.clear();
      // The connection is still open, so these never reach connect
      for (var i = 0; i < 6; i++) {
        player.play(_song(uid: "g$i", title: "T$i"));
        await settle();
      }
      expect(presence.activities, hasLength(7));
      expect(bridge.hasGivenUp, isFalse);
    });

    test("a failed send reconnects next time and tells the user", () async {
      bridge.start();
      player.play(_song());
      await settle();

      presence.failNextSet = true;
      player.setPlaying(false);
      await settle();
      expect(errors, ["Discord error: The pipe is closed."]);

      player.setPlaying(true);
      await settle();
      expect(presence.calls, [
        "connect ${DiscordPresenceBridge.applicationId}",
        "set",
        "set failed",
        "connect ${DiscordPresenceBridge.applicationId}",
        "set",
      ]);
      expect(bridge.hasGivenUp, isFalse);
    });
  });

  test("dispose clears the presence and stops listening", () async {
    bridge.start();
    player.play(_song());
    await settle();

    await bridge.dispose();
    expect(presence.calls.last, "disconnect");
    final sent = presence.activities.length;
    player.setPlaying(false);
    await settle();
    expect(presence.activities, hasLength(sent));
  });
}
