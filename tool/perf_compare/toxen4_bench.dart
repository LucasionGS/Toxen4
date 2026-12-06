// Performance bench for the comparison with Toxen3: boots the real app the
// way lib/main.dart does (bootstrap, window init, ToxenApp) and then runs the
// steps of one plan in-process, through the same controllers the UI calls.
//
// Build: flutter build linux -t tool/perf_compare/toxen4_bench.dart
// Run:   tool/perf_compare/run.sh (through toxen4_driver.ts and apphost.py)
//
// TOXEN_PERF_PLAN picks the plan:
//   ui           playing and idle samples, sidepanel open/close, search,
//                scrolling the song list, play and next
//   vis:<style>  idle sample, then 20 s of playback with frame times
// The visualizer style comes from settings.json, which the driver writes.
//
// Results go to stdout as `PERF_EVENT {json}` lines in the driver's raw
// record format; `PERF_SAMPLE <label> <seconds>` asks apphost.py to sample
// CPU and memory of the process tree. Frame times are the engine's
// FrameTiming (addTimingsCallback), in ms on the monotonic clock. Refuses to
// run unless HOME is inside a build/ folder.
import "dart:async";
import "dart:convert";
import "dart:developer" show Timeline;
import "dart:io";
import "dart:ui" show FramePhase, FrameTiming;

import "package:flutter/rendering.dart";
import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/bootstrap.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/shell/toxen_shell.dart";
import "package:toxen/components/sidepanel/sidepanel_strip.dart";
import "package:toxen/components/song_panel/song_panel.dart";
import "package:toxen/components/song_panel/song_search_state.dart";
import "package:toxen/toxen/music_player_controller.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen_app.dart";

/// Repeats of each timed step in the `ui` plan.
const _repeats = 5;
const _searchQuery = "falling stations";
const _scrollPixelsPerSecond = 2400.0;

/// FrameTimings arrive in batches, at least once a second in release builds.
const _timingsDelay = Duration(milliseconds: 1200);

Future<void> main() async {
  final home = Platform.environment["HOME"] ?? "";
  if (!home.contains("/build/")) {
    stderr.writeln("HOME is $home. Run this through tool/perf_compare/run.sh.");
    exit(2);
  }
  final plan = Platform.environment["TOXEN_PERF_PLAN"] ?? "";
  // The same start as lib/main.dart
  WidgetsFlutterBinding.ensureInitialized();
  final bench = _Bench();
  SchedulerBinding.instance.addTimingsCallback(bench._timings.addAll);
  final startup = await bootstrap();
  if (startup.platform.isDesktop) await startup.platform.window.init();
  runApp(ToxenApp(startup: startup));
  try {
    await bench.run(plan, startup.player);
    _event({"kind": "done"});
  } on Object catch (error, stack) {
    stderr.writeln("toxen4_bench failed: $error\n$stack");
    _event({"kind": "error", "message": "$error"});
  }
}

void _event(Map<String, Object?> record) {
  stdout.writeln("PERF_EVENT ${jsonEncode(record)}");
}

/// Monotonic time in ms, the clock FrameTiming uses.
double _now() => Timeline.now / 1000;

final class _Bench {
  final _timings = <FrameTiming>[];
  late MusicPlayerController _player;
  late ToxenServices _services;
  late int _songs;

  Future<void> run(String plan, MusicPlayerController player) async {
    _player = player;
    await _waitUntil(() => _find<ToxenShell>() != null, "the shell to show");
    _services = ToxenScope.of(_find<ToxenShell>()!);
    _songs = SongLibrary.songs.length;
    if (plan == "ui") {
      await _ui();
    } else if (plan.startsWith("vis:")) {
      await _visualizer(plan.substring(4));
    } else {
      throw ArgumentError(
        "Unknown TOXEN_PERF_PLAN \"$plan\". Use ui or vis:<style>.",
      );
    }
  }

  //#region Plans

  Future<void> _ui() async {
    await _settle(const Duration(seconds: 5));
    await _recordPlaying("playing-novis", 10);
    await _player.pause();
    await _wait(const Duration(seconds: 2));
    // Nothing asks for frames here, so these are the frames the app draws on
    // its own while paused
    await _recordPlaying("idle", 10);

    _services.shell.closePanel();
    await _wait(const Duration(seconds: 1));
    for (var repeat = 0; repeat < _repeats; repeat++) {
      for (final section in const ["songPanel", "settings"]) {
        await _panelOpenClose(section, repeat);
      }
    }

    _services.shell.openSection("songPanel");
    await _wait(const Duration(milliseconds: 1500));
    for (var repeat = 0; repeat < _repeats; repeat++) {
      await _search(_searchQuery, repeat);
      await _wait(const Duration(milliseconds: 500));
      await _search("", repeat);
      await _wait(const Duration(milliseconds: 800));
    }

    await _scroll(10);
    _songScroll()?.jumpTo(0);
    await _wait(const Duration(seconds: 1));

    final songs = SongLibrary.songs;
    for (var repeat = 0; repeat < _repeats; repeat++) {
      await _play(songs[repeat + 1], repeat);
    }
    for (var repeat = 0; repeat < _repeats; repeat++) {
      await _next(repeat);
    }
    await _sample("after-ui", 5);
  }

  Future<void> _visualizer(String style) async {
    await _settle(const Duration(seconds: 4));
    await _player.pause();
    await _wait(const Duration(seconds: 2));
    await _sample("idle-vis-$style", 8);
    await _player.resume();
    await _wait(const Duration(seconds: 3));
    await _recordPlaying("vis-$style", 20);
  }

  //#endregion

  //#region Steps

  /// Waits for the autoplayed song to play, then [extra].
  Future<void> _settle(Duration extra) async {
    await _waitUntil(
      () => _player.engine.isPlaying && _player.engine.position > Duration.zero,
      "the autoplayed song to play",
      timeout: const Duration(seconds: 60),
    );
    await _wait(extra);
  }

  Future<void> _sample(String label, int seconds) async {
    stdout.writeln("PERF_SAMPLE $label $seconds");
    await _wait(Duration(milliseconds: seconds * 1000 + 300));
  }

  /// Samples the process tree for [seconds] while recording the frames.
  Future<void> _recordPlaying(String scenario, int seconds) async {
    final start = _now();
    await _sample(scenario, seconds);
    final end = _now();
    await _wait(_timingsDelay);
    _frames(scenario, start, end);
  }

  /// Opens the sidepanel on [section] from closed and times until its width
  /// stops changing, with the frames drawn meanwhile; then closes it again.
  Future<void> _panelOpenClose(String section, int repeat) async {
    for (final action in const ["open", "close"]) {
      await SchedulerBinding.instance.endOfFrame;
      final start = _now();
      if (action == "open") {
        _services.shell.openSection(section);
      } else {
        _services.shell.closePanel();
      }
      final end = await _widthSettled();
      await _wait(_timingsDelay);
      final name =
          "panel-$action-${section == "songPanel" ? "music" : section}";
      _event({
        "kind": "time",
        "metric": name,
        "library": _songs,
        "repeat": repeat,
        "ms": end == null ? null : end - start,
      });
      _frames(name, start, end ?? _now(), repeat: repeat);
      await _wait(const Duration(milliseconds: 800));
    }
  }

  /// The raster end of the first frame whose panel width is the final one,
  /// once it held for 10 frames, or `null` after 3 s.
  Future<double?> _widthSettled() async {
    final started = _now();
    double? width;
    var stable = 0;
    int? settledFrame;
    var frame = 0;
    while (_now() - started < 3000) {
      await _nextFrame();
      frame++;
      final current = _panelWidth();
      if (current != null && current == width) {
        stable++;
      } else {
        stable = 0;
        settledFrame = frame;
        width = current;
      }
      if (stable >= 10 && frame > 2) {
        return _frameEndAfter(started, settledFrame! - 1);
      }
    }
    return null;
  }

  /// The raster end of the [index]th frame that started after [start], once
  /// its timing has arrived.
  Future<double?> _frameEndAfter(double start, int index) async {
    await _wait(_timingsDelay);
    final frames = _timings
        .where((t) => _ms(t, FramePhase.buildStart) >= start)
        .toList();
    if (index >= frames.length) return null;
    return _ms(frames[index], FramePhase.rasterFinish);
  }

  /// Applies a search as pressing Enter in the search field does and times
  /// until the frame with the filtered list was rasterized.
  Future<void> _search(String query, int repeat) async {
    await SchedulerBinding.instance.endOfFrame;
    final start = _now();
    SongSearchState.draft = query;
    SongSearchState.applied.value = query;
    final end = await _frameEndAfter(start, 0);
    _event({
      "kind": "time",
      "metric": query.isEmpty ? "search-clear" : "search-filter",
      "library": _songs,
      "repeat": repeat,
      "ms": end == null ? null : end - start,
    });
  }

  /// Scrolls the song list at a constant speed for [seconds], bouncing
  /// between the ends, one step per frame.
  Future<void> _scroll(int seconds) async {
    final position = _songScroll();
    if (position == null) throw StateError("The song list isn't showing.");
    var direction = 1.0;
    var last = _now();
    final start = last;
    while (last - start < seconds * 1000) {
      await _nextFrame();
      final now = _now();
      var next =
          position.pixels +
          direction * _scrollPixelsPerSecond * (now - last) / 1000;
      if (next >= position.maxScrollExtent || next <= 0) direction = -direction;
      next = next.clamp(0, position.maxScrollExtent);
      position.jumpTo(next);
      last = now;
    }
    await _wait(_timingsDelay);
    _frames("scroll", start, last);
  }

  /// Pauses, then plays [song] and times until its position moves.
  Future<void> _play(Song song, int repeat) async {
    await _player.pause();
    await _wait(const Duration(milliseconds: 600));
    await SchedulerBinding.instance.endOfFrame;
    final start = _now();
    unawaited(_player.playSong(song));
    final end = await _playing(() => _player.current == song);
    _event({
      "kind": "time",
      "metric": "play",
      "library": _songs,
      "repeat": repeat,
      "ms": end - start,
    });
  }

  /// Skips to the next song while one plays and times until its position
  /// moves.
  Future<void> _next(int repeat) async {
    final previous = _player.current;
    await SchedulerBinding.instance.endOfFrame;
    final start = _now();
    unawaited(_player.playNext());
    final end = await _playing(() => _player.current != previous);
    _event({
      "kind": "time",
      "metric": "next",
      "library": _songs,
      "repeat": repeat,
      "ms": end - start,
    });
    await _wait(const Duration(milliseconds: 1500));
  }

  /// The frame time at which [isSong] holds and the engine's position moved.
  Future<double> _playing(bool Function() isSong) async {
    final started = _now();
    while (_now() - started < 15000) {
      await _nextFrame();
      final engine = _player.engine;
      if (isSong() && engine.isPlaying && engine.position > Duration.zero) {
        return _now();
      }
    }
    throw StateError("Playback didn't start.");
  }

  //#endregion

  //#region Frames

  double _ms(FrameTiming timing, FramePhase phase) =>
      timing.timestampInMicroseconds(phase) / 1000;

  /// Reports the frames that started between [start] and [end].
  void _frames(String scenario, double start, double end, {int? repeat}) {
    final frames = _timings.where((t) {
      final begin = _ms(t, FramePhase.vsyncStart);
      return begin >= start - 17 && begin <= end + 17;
    }).toList();
    double round(double value) => (value * 1000).roundToDouble() / 1000;
    _event({
      "kind": "frames",
      "scenario": scenario,
      "library": _songs,
      "repeat": ?repeat,
      "source": "FrameTiming",
      "timestamps": [
        for (final t in frames) round(_ms(t, FramePhase.rasterFinish)),
      ],
      "buildMs": [
        for (final t in frames) round(t.buildDuration.inMicroseconds / 1000),
      ],
      "rasterMs": [
        for (final t in frames) round(t.rasterDuration.inMicroseconds / 1000),
      ],
    });
  }

  /// Resolves on the next frame, and asks for one.
  Future<void> _nextFrame() {
    final completer = Completer<void>();
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      SchedulerBinding.instance.addPostFrameCallback(
        (_) => completer.complete(),
      );
    });
    return completer.future;
  }

  //#endregion

  //#region Tree

  Element? _find<T extends Widget>([Element? root]) {
    Element? found;
    void visit(Element element) {
      if (found != null) return;
      if (element.widget is T) {
        found = element;
        return;
      }
      element.visitChildren(visit);
    }

    (root ?? WidgetsBinding.instance.rootElement)?.visitChildren(visit);
    return found;
  }

  /// Width of the panel's clip box, from the strip up.
  double? _panelWidth() {
    RenderObject? node = _find<SidepanelStrip>()?.renderObject;
    while (node != null && node is! RenderClipRRect) {
      node = node.parent;
    }
    return node is RenderClipRRect ? node.size.width : null;
  }

  ScrollPosition? _songScroll() {
    final panel = _find<SongPanel>();
    if (panel == null) return null;
    final scrollable = _find<Scrollable>(panel);
    if (scrollable is! StatefulElement) return null;
    return (scrollable.state as ScrollableState).position;
  }

  //#endregion

  Future<void> _wait(Duration duration) => Future<void>.delayed(duration);

  Future<void> _waitUntil(
    bool Function() condition,
    String what, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final started = DateTime.now();
    while (!condition()) {
      if (DateTime.now().difference(started) > timeout) {
        throw TimeoutException("Gave up waiting for $what.");
      }
      await _wait(const Duration(milliseconds: 20));
    }
  }
}
