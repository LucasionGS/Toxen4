import "package:material_ui/material_ui.dart";

import "timeline_view.dart";

/// The touch model over the timeline canvas [child]:
///
/// - Tap a clip to select it and open the inspector
///   (`TimelineInputHost.openInspector`). Tap empty space to clear the
///   selection.
/// - Drag one finger on empty space or a clip to scroll in time and across
///   lanes. Pinch to zoom around the fingers. A second finger cancels a
///   drag in progress.
/// - Long-press a clip to pick it up (with a haptic) and drag to move it,
///   with the whole selection when it is selected.
/// - The selected clip shows 24 dp handles outside its edges. Drag one to
///   resize.
/// - Long-press empty space for the context sheet ("Add here", "Paste
///   here").
/// - Tap or drag on the ruler to seek, which scrubs the playhead.
///
/// Uses the same `TimelineDrag` as the mouse input. A tap and a
/// long-press without movement are not drags.
class TimelineTouchInput extends StatefulWidget {
  /// Creates the touch input for [view].
  const TimelineTouchInput({
    super.key,
    required this.view,
    required this.child,
  });

  final TimelineInputHost view;

  /// The painted canvas.
  final Widget child;

  @override
  State<TimelineTouchInput> createState() => _TimelineTouchInputState();
}

class _TimelineTouchInputState extends State<TimelineTouchInput> {
  @override
  Widget build(BuildContext context) {
    // TODO(builder): raw pointers (Listener) for pan/pinch/long-press, as
    // today's TimelineCanvas does, plus TimelineDrag
    return widget.child;
  }
}
