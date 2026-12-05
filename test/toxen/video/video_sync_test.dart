import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/video/video_sync.dart";

/// A player that records commands and moves only when told to.
final class _FakeVideo implements VideoPlayback {
  final commands = <String>[];

  @override
  Duration position = Duration.zero;

  @override
  Duration duration = const Duration(seconds: 60);

  @override
  bool isPlaying = false;

  @override
  Future<void> play() async {
    commands.add("play");
    isPlaying = true;
  }

  @override
  Future<void> pause() async {
    commands.add("pause");
    isPlaying = false;
  }

  @override
  Future<void> seek(Duration position) async {
    commands.add("seek ${position.inMilliseconds}");
  }

  @override
  Future<void> setRate(double rate) async {
    commands.add("rate $rate");
  }
}

void main() {
  late _FakeVideo video;
  late Duration clock;
  late VideoSync sync;

  setUp(() {
    video = _FakeVideo();
    clock = Duration.zero;
    sync = VideoSync(video, now: () => clock);
  });

  VideoSyncTarget at(
    int ms, {
    bool playing = true,
    double rate = 1,
    bool visible = true,
  }) => VideoSyncTarget(
    position: Duration(milliseconds: ms),
    isPlaying: playing,
    rate: rate,
    isVisible: visible,
  );

  test("follows play and pause once each", () {
    sync.update(at(0));
    sync.update(at(100));
    expect(video.commands, ["rate 1.0", "play"]);
    sync.update(at(150, playing: false));
    sync.update(at(150, playing: false));
    expect(video.commands, ["rate 1.0", "play", "pause"]);
  });

  test("small drift is left alone", () {
    sync.update(at(0));
    video.position = const Duration(milliseconds: 4800);
    sync.update(at(5000));
    expect(video.commands.where((c) => c.startsWith("seek")), isEmpty);
  });

  test("drift past the threshold seeks to the sound", () {
    sync.update(at(0));
    video.position = const Duration(milliseconds: 1000);
    sync.update(at(5000));
    expect(video.commands, contains("seek 5000"));
  });

  test("no second seek while the player catches up", () {
    sync.update(at(0));
    video.commands.clear();
    sync.update(at(30000)); // A seek in the progress bar
    expect(video.commands, ["seek 30000"]);
    // The player still reports the old position for a while
    clock += const Duration(milliseconds: 500);
    sync.update(at(30500));
    expect(video.commands, ["seek 30000"]);
    // After the cooldown, the reported position counts again
    video.position = const Duration(milliseconds: 31000);
    clock += const Duration(milliseconds: 600);
    sync.update(at(31100));
    expect(video.commands, ["seek 30000"]);
  });

  test("a new seek during the cooldown still goes through", () {
    sync.update(at(0));
    video.commands.clear();
    sync.update(at(30000));
    clock += const Duration(milliseconds: 200);
    sync.update(at(10000));
    expect(video.commands, ["seek 30000", "seek 10000"]);
  });

  test("a seek while paused moves the paused frame", () {
    sync.update(at(0, playing: false));
    video.commands.clear();
    sync.update(at(42000, playing: false));
    expect(video.commands, ["seek 42000"]);
  });

  test("follows the playback rate", () {
    sync.update(at(0));
    sync.update(at(100, rate: 1.5));
    expect(video.commands, ["rate 1.0", "play", "rate 1.5"]);
  });

  test("the cooldown expects the picture to move at the rate", () {
    sync.update(at(0, rate: 2));
    video.commands.clear();
    sync.update(at(20000, rate: 2));
    clock += const Duration(milliseconds: 500);
    // 500 ms at double speed moved the sound by a second
    sync.update(at(21000, rate: 2));
    expect(video.commands, ["seek 20000"]);
  });

  test("a hidden picture pauses and catches up when shown", () {
    sync.update(at(0));
    sync.update(at(1000, visible: false));
    expect(video.commands.last, "pause");
    video.commands.clear();
    // The sound kept playing while hidden
    sync.update(at(20000, visible: false));
    expect(video.commands, isEmpty);
    sync.update(at(20000));
    expect(video.commands, ["seek 20000", "play"]);
  });

  test("past the end of a shorter video the last frame stays", () {
    video.duration = const Duration(seconds: 10);
    sync.update(at(0));
    video.position = const Duration(milliseconds: 9950);
    video.isPlaying = false; // Stopped at its end
    video.commands.clear();
    sync.update(at(12000));
    expect(video.commands, ["pause"]);
    clock += const Duration(seconds: 5);
    sync.update(at(17000));
    expect(video.commands, ["pause"]);
  });

  test("play is sent again when something else paused the player", () {
    sync.update(at(0));
    video.isPlaying = false; // Paused behind the sync's back
    video.commands.clear();
    clock += const Duration(milliseconds: 500);
    video.position = const Duration(milliseconds: 450);
    sync.update(at(500));
    expect(video.commands, isEmpty);
    clock += const Duration(milliseconds: 600);
    video.position = const Duration(milliseconds: 1000);
    sync.update(at(1100));
    expect(video.commands, ["play"]);
  });

  test("reset sends the state again for a new file", () {
    sync.update(at(0));
    sync.reset();
    video.commands.clear();
    sync.update(at(0));
    expect(video.commands, ["rate 1.0", "play"]);
  });
}
