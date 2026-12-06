import "../model/editor_event.dart";

/// What is under a point on the timeline canvas. `LaneLayout.hitTest`
/// returns one of these.
sealed class TimelineHit {
  /// Creates a hit at song time [timeMs], which is not snapped.
  const TimelineHit(this.timeMs);

  /// The song time under the point.
  final double timeMs;
}

/// The ruler or the waveform track. A click there seeks.
final class RulerHit extends TimelineHit {
  /// Creates a ruler hit.
  const RulerHit(super.timeMs);
}

/// Which part of a clip a point is on.
enum ClipPart { body, startEdge, endEdge }

/// A clip.
final class ClipHit extends TimelineHit {
  /// Creates a clip hit.
  const ClipHit(super.timeMs, {required this.id, required this.part});

  final EventId id;
  final ClipPart part;
}

/// Empty space in a lane. A double-click there adds an event of
/// [component].
final class LaneHit extends TimelineHit {
  /// Creates a lane hit.
  const LaneHit(super.timeMs, {required this.component});

  /// The lane's component id.
  final String component;
}

/// Below the last lane.
final class EmptyHit extends TimelineHit {
  /// Creates an empty hit.
  const EmptyHit(super.timeMs);
}
