import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/media_session_bridge.dart";
import "package:toxen/toxen/platform/taskbar.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/taskbar_bridge.dart";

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

  void changed() => notifyListeners();

  @override
  Future<void> toggle() async => calls.add("toggle");

  @override
  Future<void> pause() async => calls.add("pause");

  @override
  Future<void> seek(Duration target) async => calls.add("seek");

  @override
  Future<void> playNext() async => calls.add("next");

  @override
  Future<void> playPrev() async => calls.add("previous");
}

/// A taskbar that records the updates and lets the test press buttons.
class _FakeTaskbar implements Taskbar {
  final updates = <String>[];
  final presses = StreamController<TaskbarButton>.broadcast();

  @override
  bool get isAvailable => true;

  @override
  Stream<TaskbarButton> get buttonPresses => presses.stream;

  @override
  Future<void> setPlaying({
    required bool playing,
    required bool hasSong,
  }) async => updates.add("buttons playing=$playing song=$hasSong");

  @override
  Future<void> setProgress(double? progress, {bool paused = false}) async =>
      updates.add("progress $progress${paused ? " paused" : ""}");
}

void main() {
  test("mirrors play state and progress, without repeats", () {
    final player = _FakePlayer();
    final taskbar = _FakeTaskbar();
    TaskbarBridge(player: player, taskbar: taskbar).start();
    expect(taskbar.updates, [
      "buttons playing=false song=false",
      "progress null",
    ]);

    taskbar.updates.clear();
    player
      ..current = Song(uid: "a")
      ..duration = const Duration(seconds: 100)
      ..isPlaying = true
      ..changed();
    player.position.value = const Duration(seconds: 25);
    // Below one step of the bar: nothing is sent
    player.position.value = const Duration(seconds: 25, milliseconds: 20);
    player
      ..isPlaying = false
      ..changed();
    expect(taskbar.updates, [
      "buttons playing=true song=true",
      "progress 0.0",
      "progress 0.25",
      "buttons playing=false song=true",
      "progress 0.25 paused",
    ]);

    taskbar.updates.clear();
    player
      ..current = null
      ..changed();
    player.position.value = Duration.zero;
    expect(taskbar.updates, [
      "buttons playing=false song=false",
      "progress null",
    ]);
  });

  test("runs the player action of each button", () async {
    final player = _FakePlayer();
    final taskbar = _FakeTaskbar();
    TaskbarBridge(player: player, taskbar: taskbar).start();
    taskbar.presses
      ..add(TaskbarButton.previous)
      ..add(TaskbarButton.playPause)
      ..add(TaskbarButton.next);
    await pumpEventQueue();
    expect(player.calls, ["previous", "toggle", "next"]);
  });
}
