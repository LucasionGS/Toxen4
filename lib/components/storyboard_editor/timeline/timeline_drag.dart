import "package:material_ui/material_ui.dart";

import "timeline_hit.dart";
import "timeline_view.dart";

/// What the timeline paints on top of the clips, which is input state the
/// document doesn't hold: the hovered target, the marquee, and the snap
/// line of a drag.
///
/// Changing it repaints the timeline without rebuilding it.
class TimelineOverlay extends ChangeNotifier {
  /// The hovered target, for cursors and edge highlights (mouse only).
  TimelineHit? get hover {
    // TODO(builder)
    throw UnimplementedError();
  }

  set hover(TimelineHit? value) {
    // TODO(builder): notify only on change
    throw UnimplementedError();
  }

  /// The marquee in canvas pixels while one is dragged.
  Rect? get marquee {
    // TODO(builder)
    throw UnimplementedError();
  }

  set marquee(Rect? value) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The song time a drag snapped to, drawn as a guide line, or null.
  double? get snapLineMs {
    // TODO(builder)
    throw UnimplementedError();
  }

  set snapLineMs(double? value) {
    // TODO(builder)
    throw UnimplementedError();
  }
}

/// The modifiers in effect for a press or a move. On touch they come from
/// the gesture: a long-press pick-up is a plain move with snapping on.
@immutable
final class DragModifiers {
  /// Creates modifiers. All are off by default.
  const DragModifiers({
    this.isAdditive = false,
    this.isDuplicate = false,
    this.isSnapBypassed = false,
  });

  /// Shift or Ctrl at the press: toggle the clip in the selection, or add a
  /// marquee to it.
  final bool isAdditive;

  /// Alt at the press: drag copies and leave the originals.
  final bool isDuplicate;

  /// Shift held during the drag: don't snap to the grid.
  final bool isSnapBypassed;
}

/// One drag on the timeline canvas, from press to release, for mouse and
/// touch alike:
///
/// - [ClipHit] body: move the selection. The clip is selected first when
///   it isn't, so a drag moves only it, or the whole selection when it is
///   part of one. The grabbed clip's start snaps, and the others keep their
///   offsets to it. A duplicate drag moves copies instead
///   (`DuplicateEvents` with `copyIds`).
/// - [ClipHit] edge: resize that event (`SetEventTimes`), snapping the
///   edge.
/// - [LaneHit] or [EmptyHit]: marquee select. A marquee with
///   `isAdditive` adds to the selection.
/// - [RulerHit]: scrub. Each move seeks, and the song pauses while
///   scrubbing.
///
/// Moves and resizes run inside `EditorState.beginGesture` /
/// `endGesture`, so a drag is one undo step. Clips stay in their lane: a
/// component has one lane, so vertical motion is ignored. Near the left or
/// right edge the view scrolls while dragging, which [autoScroll] handles
/// each frame.
class TimelineDrag {
  /// Starts a drag at canvas [point] on [hit].
  TimelineDrag.start(
    this.view, {
    required TimelineHit hit,
    required Offset point,
    required DragModifiers modifiers,
  }) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The timeline the drag is on.
  final TimelineInputHost view;

  /// Whether the pointer has moved past the drag threshold. Before that, a
  /// release counts as a click.
  bool get hasMoved {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The pointer moved to canvas [point].
  void update(Offset point, DragModifiers modifiers) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Scrolls the view when the pointer is held near an edge, and
  /// re-applies the drag at the new scroll. The input widget calls it every
  /// frame while dragging.
  void autoScroll() {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The pointer was released: commits the gesture and clears the overlay.
  void end() {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Esc or a second finger: puts everything back.
  void cancel() {
    // TODO(builder)
    throw UnimplementedError();
  }
}
