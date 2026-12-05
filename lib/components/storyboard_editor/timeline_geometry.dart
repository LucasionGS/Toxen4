import "dart:math" as math;

import "../../toxen/storyboard/storyboard.dart";

/// Where things are on the storyboard timeline for one frame (Toxen3
/// `storyboardRenderer`, `StoryboardEditor.tsx:584-975`): beat lines, event
/// rows, and the conversions between canvas x and song time.
///
/// Pure, so the hit-testing and snapping are tested without a canvas. All
/// positions are in the canvas's own [width] x [height] space (1920 x 200,
/// stretched to the widget like Toxen3's `<canvas>`), times in milliseconds
/// and [zoom] in canvas pixels per millisecond.
final class TimelineGeometry {
  /// Lays out a frame at [songTimeMs] for [events] in the order they are
  /// stored.
  TimelineGeometry({
    required this.songTimeMs,
    required this.bpm,
    required this.bpmOffsetMs,
    required this.zoom,
    required List<StoryboardEvent> events,
    this.width = canvasWidth,
    this.height = canvasHeight,
  }) {
    _layoutBeats();
    _layoutEvents(events);
  }

  /// The canvas's logical size (Toxen3 `<canvas width={1920} height={200}>`).
  static const canvasWidth = 1920.0;
  static const canvasHeight = 200.0;

  /// How close to an event's edge counts as grabbing the edge
  /// (`eventBorderSelectSize`).
  static const edgeGrab = 10.0;

  /// Zoom limits and the factor of one wheel step (`0.9` / `1.1`).
  static const minZoom = 0.1;
  static const maxZoom = 10.0;

  static const _eventMargin = 2.0;
  static const _minRowHeight = 24.0;

  final double songTimeMs;
  final double bpm;
  final double bpmOffsetMs;
  final double zoom;
  final double width;
  final double height;

  final List<double> _quarterBeats = [];
  final List<TimelineBeat> _beats = [];
  final List<TimelineEventBox> _boxes = [];

  /// The playhead's x: a quarter of the width.
  double get playheadX => width * 0.25;

  /// Quarter-beat line positions on the canvas, left to right; snapping
  /// picks the nearest.
  List<double> get quarterBeats => _quarterBeats;

  /// Full beats with their numbers.
  List<TimelineBeat> get beats => _beats;

  /// The events in view, one row each, in storage order.
  List<TimelineEventBox> get boxes => _boxes;

  /// The row height of the events in view.
  double get rowHeight => math.max(_minRowHeight, height / (_boxes.length + 1));

  /// The song time at canvas [x], rounded to the millisecond
  /// (`positionToTime`).
  double timeAt(double x) =>
      ((x - playheadX) / zoom + songTimeMs).roundToDouble();

  /// The canvas x of [timeMs].
  double xOf(double timeMs) => playheadX + (timeMs - songTimeMs) * zoom;

  /// The quarter-beat line nearest to [x], or [x] when none is in view
  /// (`getNearestBeatFrom`).
  double snap(double x) {
    if (_quarterBeats.isEmpty) return x;
    var nearest = _quarterBeats.first;
    for (final position in _quarterBeats) {
      if ((position - x).abs() < (nearest - x).abs()) nearest = position;
    }
    return nearest;
  }

  /// The event box under ([x], [y]), with the edge grab margin on both
  /// sides, or null (`getHoveredEvent`). The first box in storage order
  /// wins.
  TimelineEventBox? hitTest(double x, double y) {
    for (final box in _boxes) {
      if (x + edgeGrab < box.startX || x - edgeGrab > box.endX) continue;
      if (y < box.top || y > box.hitBottom) continue;
      return box;
    }
    return null;
  }

  /// Which edge of [box] [x] grabs, or null for its middle. The start edge
  /// wins when both are near (a short event).
  TimelineEdge? edgeAt(TimelineEventBox box, double x) {
    if ((box.startX - x).abs() < edgeGrab) return TimelineEdge.start;
    if ((box.endX - x).abs() < edgeGrab) return TimelineEdge.end;
    return null;
  }

  void _layoutBeats() {
    final beatMs = 60000 / bpm;
    final full = beatMs * zoom;
    final quarter = full / 4;
    // JavaScript `%` keeps the sign of the dividend, as `remainder` does
    final offset = (songTimeMs - bpmOffsetMs).remainder(beatMs) * zoom;
    final offsetPos = playheadX % full;
    final quarterCount = width / quarter + 2;
    for (var i = 1; i < quarterCount; i++) {
      final position = offsetPos + i * quarter - offset - quarter * 2;
      if (position >= 0 && position <= width) _quarterBeats.add(position);
    }
    final fullCount = width / full + 2;
    for (var i = 1; i < fullCount; i++) {
      final position = offsetPos + i * full - offset - full * 2;
      if (position < 0 || position > width) continue;
      // Toxen3 numbers each line from the song time plus i beats
      final number =
          ((songTimeMs - bpmOffsetMs + i * beatMs) / beatMs).floor() + 1;
      _beats.add(TimelineBeat(position, number));
    }
  }

  void _layoutEvents(List<StoryboardEvent> events) {
    final visible = <(int, StoryboardEvent)>[];
    for (var i = 0; i < events.length; i++) {
      final event = events[i];
      final start = _ms(event.start);
      final end = _ms(event.end);
      if ((start - songTimeMs) * zoom <= width &&
          (end - songTimeMs) * zoom >= -width) {
        visible.add((i, event));
      }
    }
    final rowHeight = math.max(_minRowHeight, height / (visible.length + 1));
    for (var row = 0; row < visible.length; row++) {
      final (index, event) = visible[row];
      final start = _ms(event.start);
      final end = _ms(event.end);
      final startX = xOf(start);
      final endX = startX + (end - start) * zoom;
      final top = row * rowHeight + _eventMargin;
      _boxes.add(
        TimelineEventBox(
          index: index,
          event: event,
          startX: startX,
          endX: endX,
          top: top,
          height: rowHeight - _eventMargin * 2,
          hitBottom: top + rowHeight,
        ),
      );
    }
  }
}

/// A full beat line.
final class TimelineBeat {
  /// Creates a beat at canvas [x] numbered [number].
  const TimelineBeat(this.x, this.number);

  final double x;

  /// 1 for the beat at the BPM offset; drawn only when positive.
  final int number;
}

/// One event's box on the timeline.
final class TimelineEventBox {
  /// Creates a box.
  const TimelineEventBox({
    required this.index,
    required this.event,
    required this.startX,
    required this.endX,
    required this.top,
    required this.height,
    required this.hitBottom,
  });

  /// The event's index in the editor's list.
  final int index;

  final StoryboardEvent event;

  /// Canvas x of the start and the end. The box is drawn at least 20 wide,
  /// but grabbing uses these.
  final double startX;
  final double endX;

  final double top;
  final double height;

  /// The bottom of the hover area, which takes in the margin below.
  final double hitBottom;

  /// The drawn width (`Math.max(20, xEnd - xStart)`).
  double get drawWidth => math.max(20, endX - startX);
}

/// An edge of an event being resized.
enum TimelineEdge { start, end }

/// The next quarter beat after [timeMs] on the grid of [bpm] starting at
/// [bpmOffsetMs] ("Snap to Beat", `StoryboardEditor.tsx:500-510`).
double nextQuarterBeat(double timeMs, double bpm, double bpmOffsetMs) {
  final interval = 60000 / bpm / 4;
  final index = ((timeMs - bpmOffsetMs) / interval).floor();
  return (index + 1) * interval + bpmOffsetMs;
}

/// [zoom] after one wheel step: zoomed out for a positive [deltaY], in for a
/// negative one, kept within [TimelineGeometry.minZoom] and
/// [TimelineGeometry.maxZoom].
double wheelZoom(double zoom, double deltaY) =>
    (zoom * (deltaY > 0 ? 0.9 : 1.1)).clamp(
      TimelineGeometry.minZoom,
      TimelineGeometry.maxZoom,
    );

double _ms(Duration time) => time.inMicroseconds / 1000;
