import "package:material_ui/material_ui.dart";

import "timeline_view.dart";

/// The desktop mouse model over the timeline canvas [child]:
///
/// - Click a clip to select it. Shift or Ctrl click adds or removes it.
/// - Drag a clip to move it. Drag its edge to resize it. Alt+drag drags
///   copies. Hold Shift while dragging to skip snapping.
/// - Drag empty space for a marquee (with Shift, add to the selection). A
///   plain click on empty space clears the selection.
/// - Double-click an empty lane to add an event of that lane's component
///   at that time. Double-click a clip to open the inspector.
/// - Right click for the context menu (`timelineMenuActions`).
/// - Click or drag the ruler to seek.
/// - Wheel scrolls in time, Ctrl+wheel zooms at the cursor, Shift+wheel
///   scrolls the lanes. Trackpad pan scrolls both ways, and trackpad pinch
///   zooms.
/// - Hovering sets the cursor (resize at edges, grab on clips) and
///   `TimelineOverlay.hover`.
///
/// Keyboard shortcuts are not handled here; the editor's key handler takes
/// them.
class TimelineMouseInput extends StatefulWidget {
  /// Creates the mouse input for [view].
  const TimelineMouseInput({
    super.key,
    required this.view,
    required this.child,
  });

  final TimelineInputHost view;

  /// The painted canvas.
  final Widget child;

  @override
  State<TimelineMouseInput> createState() => _TimelineMouseInputState();
}

class _TimelineMouseInputState extends State<TimelineMouseInput> {
  @override
  Widget build(BuildContext context) {
    // TODO(builder): Listener + MouseRegion, TimelineDrag
    return widget.child;
  }
}
