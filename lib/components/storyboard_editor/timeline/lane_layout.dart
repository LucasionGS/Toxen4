import "dart:math" as math;
import "dart:ui" show Offset, Rect;

import "../model/component_catalog.dart";
import "../model/editor_document.dart";
import "../model/editor_event.dart";
import "../model/editor_viewport.dart";
import "timeline_hit.dart";
import "timeline_metrics.dart";

/// One clip in a lane: an event and the sub-row it was packed into.
final class LaneClip {
  /// Creates a clip.
  const LaneClip({required this.event, required this.row});

  final EditorEvent event;

  /// The sub-row in its lane, from 0 at the top.
  final int row;

  /// The event's id.
  EventId get id => event.id;
}

/// The lane of one component.
final class Lane {
  /// Creates a lane.
  const Lane({
    required this.component,
    required this.category,
    required this.rowCount,
    required this.top,
    required this.height,
    required this.clips,
  });

  /// The component id every clip in the lane has.
  final String component;

  final ComponentCategory category;

  /// How many sub-rows overlapping clips needed. It is at least 1.
  final int rowCount;

  /// The lane's top in content pixels (0 = the top of the first lane).
  final double top;

  /// The lane's height, with its padding.
  final double height;

  /// The clips sorted by start.
  final List<LaneClip> clips;

  /// The number of events, for the lane header.
  int get count => clips.length;
}

/// The timeline's lanes, worked out from a document. This is pure, so
/// packing, hit testing and marquee selection are tested without widgets.
///
/// There is one lane per component that has events, plus
/// `EditorState.extraLanes`. Lanes are ordered by [ComponentCategory], then
/// by registry order within a category, then by id for unknown components.
/// Overlapping events of one component are packed greedily by start into
/// sub-rows: each goes in the first row that is free at its start. Nothing
/// is stored in the file.
///
/// Lane y is in content pixels. Canvas y is content y plus `tracksTop`
/// minus `EditorViewport.scrollY`. Canvas x is `EditorViewport.xOf`.
final class LaneLayout {
  /// Creates a layout from lanes laid out already. Use [LaneLayout.compute].
  const LaneLayout({
    required this.lanes,
    required this.contentHeight,
    required this.metrics,
  });

  /// Lays out [document]'s events, with empty lanes for [extraLanes] that
  /// have no events.
  factory LaneLayout.compute(
    EditorDocument document, {
    Set<String> extraLanes = const {},
    required TimelineMetrics metrics,
  }) {
    final eventsOf = <String, List<EditorEvent>>{};
    for (final event in document.events) {
      (eventsOf[event.component] ??= []).add(event);
    }
    for (final component in extraLanes) {
      eventsOf.putIfAbsent(component, () => []);
    }

    final order = {
      for (final category in ComponentCategory.values)
        category: [
          for (final component in ComponentCatalog.inCategory(category))
            component.id,
        ],
    };
    int registryIndex(String component) {
      final index = order[ComponentCatalog.category(component)]!.indexOf(
        component,
      );
      return index < 0 ? order.length * 1000 : index;
    }

    final components = eventsOf.keys.toList()
      ..sort((a, b) {
        final byCategory = ComponentCatalog.category(a).index
            .compareTo(ComponentCatalog.category(b).index);
        if (byCategory != 0) return byCategory;
        final byRegistry = registryIndex(a).compareTo(registryIndex(b));
        return byRegistry != 0 ? byRegistry : a.compareTo(b);
      });

    final lanes = <Lane>[];
    var top = 0.0;
    for (final component in components) {
      final events = eventsOf[component]!;
      final rowEnds = <Duration>[];
      final clips = <LaneClip>[];
      for (final event in events) {
        final start = event.event.start;
        var row = rowEnds.indexWhere((end) => end <= start);
        if (row < 0) {
          row = rowEnds.length;
          rowEnds.add(event.event.end);
        } else {
          rowEnds[row] = event.event.end;
        }
        clips.add(LaneClip(event: event, row: row));
      }
      final rowCount = math.max(1, rowEnds.length);
      final height = clips.isEmpty
          ? metrics.emptyLaneHeight
          : rowCount * metrics.rowHeight + 2 * metrics.lanePadding;
      lanes.add(
        Lane(
          component: component,
          category: ComponentCatalog.category(component),
          rowCount: rowCount,
          top: top,
          height: height,
          clips: List.unmodifiable(clips),
        ),
      );
      top += height + metrics.laneGap;
    }
    return LaneLayout(
      lanes: List.unmodifiable(lanes),
      contentHeight: lanes.isEmpty ? 0 : top - metrics.laneGap,
      metrics: metrics,
    );
  }

  /// The lanes, top to bottom.
  final List<Lane> lanes;

  /// The height of all lanes together.
  final double contentHeight;

  final TimelineMetrics metrics;

  /// [component]'s lane, or null.
  Lane? laneOf(String component) {
    for (final lane in lanes) {
      if (lane.component == component) return lane;
    }
    return null;
  }

  /// The lane at content y [contentY], or null in a gap or below the last
  /// lane.
  Lane? laneAt(double contentY) {
    for (final lane in lanes) {
      if (contentY >= lane.top && contentY < lane.top + lane.height) {
        return lane;
      }
    }
    return null;
  }

  /// The clip of event [id], or null.
  LaneClip? clipOf(EventId id) {
    for (final lane in lanes) {
      for (final clip in lane.clips) {
        if (clip.id == id) return clip;
      }
    }
    return null;
  }

  Rect _rectIn(
    Lane lane,
    LaneClip clip,
    EditorViewport viewport,
    double tracksTop,
  ) {
    final left = viewport.xOf(clip.event.startMs);
    final right = viewport.xOf(clip.event.endMs);
    final top =
        tracksTop +
        lane.top -
        viewport.scrollY +
        metrics.lanePadding +
        clip.row * metrics.rowHeight;
    return Rect.fromLTWH(
      left,
      top,
      math.max(right - left, metrics.minClipWidth),
      metrics.rowHeight,
    );
  }

  /// [clip]'s rectangle on the canvas. It is at least
  /// `metrics.minClipWidth` wide.
  Rect clipRect(
    LaneClip clip,
    EditorViewport viewport, {
    required double tracksTop,
  }) {
    final lane = laneOf(clip.event.component);
    if (lane == null) {
      throw ArgumentError.value(clip, "clip", "The clip isn't in this layout.");
    }
    return _rectIn(lane, clip, viewport, tracksTop);
  }

  /// What is at canvas [point]. A clip's edges are grabbed within
  /// `metrics.edgeGrab`. The clips in [withHandles] (the touch layout's
  /// selected clip) also grab their edges on handles `metrics.handleWidth`
  /// wide outside the clip. Where clips overlap, the one drawn on top wins,
  /// which is the later one in a row.
  TimelineHit hitTest(
    Offset point,
    EditorViewport viewport, {
    required double tracksTop,
    Set<EventId> withHandles = const {},
  }) {
    final time = viewport.timeAt(point.dx);
    if (point.dy < tracksTop) return RulerHit(time);
    final contentY = point.dy - tracksTop + viewport.scrollY;
    if (lanes.isEmpty || contentY >= contentHeight || contentY < 0) {
      return EmptyHit(time);
    }
    // A point in the gap between two lanes belongs to the lane above
    final lane =
        laneAt(contentY) ??
        lanes.lastWhere(
          (lane) => lane.top <= contentY,
          orElse: () => lanes.first,
        );

    final rects = [
      for (final clip in lane.clips)
        (clip, _rectIn(lane, clip, viewport, tracksTop)),
    ];
    final inRow = rects
        .where(
          (entry) => point.dy >= entry.$2.top && point.dy < entry.$2.bottom,
        )
        .toList()
        .reversed
        .toList();

    if (metrics.handleWidth > 0) {
      for (final (clip, rect) in inRow) {
        if (!withHandles.contains(clip.id)) continue;
        if (point.dx >= rect.left - metrics.handleWidth &&
            point.dx < rect.left + _grabWidth(rect)) {
          return ClipHit(time, id: clip.id, part: ClipPart.startEdge);
        }
        if (point.dx > rect.right - _grabWidth(rect) &&
            point.dx <= rect.right + metrics.handleWidth) {
          return ClipHit(time, id: clip.id, part: ClipPart.endEdge);
        }
      }
    }
    for (final (clip, rect) in inRow) {
      if (point.dx < rect.left || point.dx > rect.right) continue;
      final grab = _grabWidth(rect);
      final part = point.dx < rect.left + grab
          ? ClipPart.startEdge
          : point.dx > rect.right - grab
          ? ClipPart.endEdge
          : ClipPart.body;
      return ClipHit(time, id: clip.id, part: part);
    }
    return LaneHit(time, component: lane.component);
  }

  // The edge zone inside a clip. A narrow clip keeps a body in the middle.
  double _grabWidth(Rect rect) => math.min(metrics.edgeGrab, rect.width / 3);

  /// The ids of the clips that a marquee from canvas [rect] touches.
  Set<EventId> clipsIn(
    Rect rect,
    EditorViewport viewport, {
    required double tracksTop,
  }) {
    final ids = <EventId>{};
    for (final lane in lanes) {
      for (final clip in lane.clips) {
        if (rect.overlaps(_rectIn(lane, clip, viewport, tracksTop))) {
          ids.add(clip.id);
        }
      }
    }
    return ids;
  }
}
