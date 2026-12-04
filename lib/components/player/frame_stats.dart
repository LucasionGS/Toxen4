import "dart:ui";

import "package:flutter/foundation.dart";
import "package:flutter/scheduler.dart";

/// Frame rate and build and raster times over the last frames.
@immutable
final class FrameStatsSnapshot {
  /// Creates a snapshot.
  const FrameStatsSnapshot({
    required this.frames,
    required this.fps,
    required this.buildAvgMs,
    required this.buildP90Ms,
    required this.rasterAvgMs,
    required this.rasterP90Ms,
  });

  /// A snapshot of no frames.
  static const empty = FrameStatsSnapshot(
    frames: 0,
    fps: 0,
    buildAvgMs: 0,
    buildP90Ms: 0,
    rasterAvgMs: 0,
    rasterP90Ms: 0,
  );

  /// Number of frames the values are taken from.
  final int frames;

  /// Frames per second over the window.
  final double fps;

  /// Average time on the UI thread (build, layout, paint) in milliseconds.
  final double buildAvgMs;

  /// 90th percentile of the UI thread time in milliseconds.
  final double buildP90Ms;

  /// Average time on the raster thread in milliseconds.
  final double rasterAvgMs;

  /// 90th percentile of the raster thread time in milliseconds.
  final double rasterP90Ms;

  @override
  String toString() =>
      "fps ${fps.toStringAsFixed(1)} | "
      "build ${buildAvgMs.toStringAsFixed(1)}/${buildP90Ms.toStringAsFixed(1)} ms | "
      "raster ${rasterAvgMs.toStringAsFixed(1)}/${rasterP90Ms.toStringAsFixed(1)} ms "
      "($frames frames)";
}

/// Collects engine frame timings and publishes [FrameStatsSnapshot]s.
///
/// Timings arrive in batches from the engine, so [snapshot] updates a few
/// times a second at most. Call [dispose] to stop listening.
final class FrameStats {
  /// Starts listening for frame timings.
  FrameStats() {
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  /// Number of frames [snapshot] covers.
  static const windowFrames = 120;

  final _timings = <FrameTiming>[];

  /// The statistics over the newest [windowFrames] frames.
  final snapshot = ValueNotifier<FrameStatsSnapshot>(FrameStatsSnapshot.empty);

  /// Stops listening and releases [snapshot].
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    snapshot.dispose();
  }

  void _onTimings(List<FrameTiming> timings) {
    _timings.addAll(timings);
    if (_timings.length > windowFrames) {
      _timings.removeRange(0, _timings.length - windowFrames);
    }
    snapshot.value = _compute();
  }

  FrameStatsSnapshot _compute() {
    final count = _timings.length;
    if (count < 2) return FrameStatsSnapshot.empty;
    final build = [for (final t in _timings) t.buildDuration.inMicroseconds];
    final raster = [for (final t in _timings) t.rasterDuration.inMicroseconds];
    final spanMicros =
        _timings.last.timestampInMicroseconds(FramePhase.vsyncStart) -
        _timings.first.timestampInMicroseconds(FramePhase.vsyncStart);
    return FrameStatsSnapshot(
      frames: count,
      fps: spanMicros <= 0 ? 0 : (count - 1) * 1e6 / spanMicros,
      buildAvgMs: _average(build),
      buildP90Ms: _percentile(build, 0.9),
      rasterAvgMs: _average(raster),
      rasterP90Ms: _percentile(raster, 0.9),
    );
  }

  static double _average(List<int> micros) =>
      micros.reduce((a, b) => a + b) / micros.length / 1000;

  static double _percentile(List<int> micros, double fraction) {
    final sorted = [...micros]..sort();
    final index = ((sorted.length - 1) * fraction).round();
    return sorted[index] / 1000;
  }
}
