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
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The lanes, top to bottom.
  final List<Lane> lanes;

  /// The height of all lanes together.
  final double contentHeight;

  final TimelineMetrics metrics;

  /// [component]'s lane, or null.
  Lane? laneOf(String component) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The lane at content y [contentY], or null in a gap or below the last
  /// lane.
  Lane? laneAt(double contentY) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The clip of event [id], or null.
  LaneClip? clipOf(EventId id) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// [clip]'s rectangle on the canvas. It is at least
  /// `metrics.minClipWidth` wide.
  Rect clipRect(
    LaneClip clip,
    EditorViewport viewport, {
    required double tracksTop,
  }) {
    // TODO(builder)
    throw UnimplementedError();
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
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The ids of the clips that a marquee from canvas [rect] touches.
  Set<EventId> clipsIn(
    Rect rect,
    EditorViewport viewport, {
    required double tracksTop,
  }) {
    // TODO(builder)
    throw UnimplementedError();
  }
}
