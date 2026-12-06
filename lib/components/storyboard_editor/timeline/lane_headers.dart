import "package:material_ui/material_ui.dart";

import "timeline_view.dart";

/// The column left of the lanes, scrolled with them (`viewport.scrollY`).
/// It has a blank cell beside the ruler and waveform, then one header per
/// lane, then "+ Add lane".
///
/// On desktop a header shows the category icon, the component name, the
/// event count, and a "+" that adds an event of that component at the
/// playhead (`EditorActions.addEventAt`). On touch a header shows only the
/// icon (`metrics.headerWidth` = 44). A tap on it shows the name in a
/// tooltip, and a long-press adds an event at the playhead.
///
/// "+ Add lane" calls `view.pickComponent` and then
/// `EditorState.addLane`.
class LaneHeaders extends StatelessWidget {
  /// Creates the headers of [view].
  const LaneHeaders({super.key, required this.view});

  final TimelineInputHost view;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return SizedBox(width: view.metrics.headerWidth);
  }
}
