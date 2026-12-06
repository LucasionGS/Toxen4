import "package:material_ui/material_ui.dart";

import "../../../theme/toxen_colors.dart";
import "../../music_controls/time_format.dart";
import "../storyboard_editor_session.dart";
import "../tempo/tempo_panel.dart";
import "inspector_widgets.dart";

/// What the inspector shows with nothing selected: the storyboard's event
/// count and length, the `TempoPanel`, and a hint ("Select a clip to edit
/// it. Double-click a lane to add one.").
class StoryboardSettingsPanel extends StatelessWidget {
  /// Creates the panel.
  const StoryboardSettingsPanel({
    super.key,
    required this.session,
    this.isTouch = false,
    this.scrollController,
  });

  final StoryboardEditorSession session;
  final bool isTouch;

  /// The controller of the panel's scroll view, when a sheet drives it.
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final state = session.state;
    return SingleChildScrollView(
      controller: scrollController,
      padding: const EdgeInsets.all(16),
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          final events = state.document.events;
          var lengthMs = 0.0;
          for (final event in events) {
            if (event.endMs > lengthMs) lengthMs = event.endMs;
          }
          final length = formatTimestamp(
            Duration(microseconds: (lengthMs * 1000).round()),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              const InspectorHeading("Storyboard"),
              Text(
                "${events.length} event${events.length == 1 ? "" : "s"}"
                "${events.isEmpty ? "" : ", ending at $length"}",
                style: TextStyle(color: colors.textSecondary, fontSize: 14),
              ),
              Text(
                isTouch
                    ? "Tap a clip to edit it. Long-press a lane to add one."
                    : "Select a clip to edit it. Double-click a lane to add "
                          "one.",
                style: TextStyle(color: colors.textMuted, fontSize: 13),
              ),
              const InspectorHeading("Tempo and grid"),
              TempoPanel(session: session, isTouch: isTouch),
            ],
          );
        },
      ),
    );
  }
}
