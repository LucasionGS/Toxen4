import "package:material_ui/material_ui.dart";

/// The desktop timeline dock: [child] (the transport and the timeline) under
/// a drag handle that sets its height, between [minHeight] and 70 % of the
/// editor. The height is kept for the session.
class TimelineDock extends StatefulWidget {
  /// Creates the dock.
  const TimelineDock({super.key, required this.child});

  final Widget child;

  /// The smallest and default heights.
  static const minHeight = 160.0;
  static const defaultHeight = 280.0;

  @override
  State<TimelineDock> createState() => _TimelineDockState();
}

class _TimelineDockState extends State<TimelineDock> {
  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return SizedBox(height: TimelineDock.defaultHeight, child: widget.child);
  }
}

/// How far the phone inspector sheet is open.
enum InspectorSheetState { hidden, peek, expanded }

/// The phone inspector: a bottom sheet over the timeline, or a side sheet
/// in landscape, that shows [child] (`EventInspector(isTouch: true)`).
/// Dragging its grip moves it between [InspectorSheetState]s. Peek is 30 %
/// of the height. Selecting a clip opens it to peek, and clearing the
/// selection hides it.
class InspectorSheet extends StatefulWidget {
  /// Creates the sheet.
  const InspectorSheet({
    super.key,
    required this.state,
    required this.child,
    this.isSide = false,
  });

  /// The sheet's state. The layout owns it and sets it from the timeline's
  /// callbacks.
  final ValueNotifier<InspectorSheetState> state;

  final Widget child;

  /// A side sheet (phone landscape) instead of a bottom sheet.
  final bool isSide;

  /// The share of the height the sheet takes at peek.
  static const peekFraction = 0.3;

  @override
  State<InspectorSheet> createState() => _InspectorSheetState();
}

class _InspectorSheetState extends State<InspectorSheet> {
  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}
