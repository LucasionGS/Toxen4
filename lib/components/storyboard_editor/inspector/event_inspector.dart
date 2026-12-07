import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_button.dart";
import "../../../theme/kit/toxen_checkbox.dart";
import "../../../theme/toxen_colors.dart";
import "../../../toxen/storyboard/storyboard_component.dart";
import "../../../toxen/storyboard/storyboard_writer.dart";
import "../model/component_catalog.dart";
import "../model/editor_actions.dart";
import "../model/editor_commands.dart";
import "../model/editor_event.dart";
import "../storyboard_editor_session.dart";
import "argument_editor.dart";
import "component_picker.dart";
import "event_time_fields.dart";
import "inspector_widgets.dart";
import "storyboard_settings_panel.dart";

/// The inspector. It edits the selection live while the preview plays, with
/// no dialog and no Save button of its own. Every change is a command on
/// `session.state`.
///
/// - Nothing selected: `StoryboardSettingsPanel` (BPM, offset, tap tempo,
///   grid).
/// - One event, or several with a primary: the header (category icon,
///   `ComponentSelectField`), `EventTimeFields`, a "Run once" checkbox, one
///   `ArgumentEditor` per argument of the component, then Duplicate and
///   Delete.
/// - Several events: "N events selected", then the time fields and argument
///   editors when they all share one component (they edit all of them, and
///   differing values show as mixed), then Duplicate, Copy and Delete.
///
/// Rebuilds on `session.state` only. It never listens to the frame.
class EventInspector extends StatelessWidget {
  /// Creates the inspector of [session].
  const EventInspector({
    super.key,
    required this.session,
    this.isTouch = false,
    this.scrollController,
  });

  final StoryboardEditorSession session;

  /// Whether to use touch sizes and one column (the mobile sheet).
  final bool isTouch;

  /// The controller of the inspector's scroll view, when a sheet drives it.
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final state = session.state;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final selection = state.selection;
        final events = state.document.byIds(selection.ids);
        if (events.isEmpty) {
          return StoryboardSettingsPanel(
            session: session,
            isTouch: isTouch,
            scrollController: scrollController,
          );
        }
        final primary = events.firstWhere(
          (event) => event.id == selection.primary,
          orElse: () => events.first,
        );
        final ids = {for (final event in events) event.id};
        return SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.all(16),
          child: _Content(
            session: session,
            events: events,
            ids: ids,
            primary: primary,
            isTouch: isTouch,
          ),
        );
      },
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({
    required this.session,
    required this.events,
    required this.ids,
    required this.primary,
    required this.isTouch,
  });

  final StoryboardEditorSession session;
  final List<EditorEvent> events;
  final Set<EventId> ids;
  final EditorEvent primary;
  final bool isTouch;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final state = session.state;
    final isMulti = events.length > 1;
    final isSameComponent = events.every(
      (event) => event.component == primary.component,
    );
    final component = isSameComponent
        ? ComponentCatalog.component(primary.component)
        : null;
    final idsKey = (ids.map((id) => id.value).toList()..sort()).join(",");
    final isOnceMixed = events.any(
      (event) => event.event.once != primary.event.once,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        InspectorHeading(
          isMulti ? "${events.length} events selected" : "Event",
        ),
        ComponentSelectField(
          value: primary.component,
          isMixed: !isSameComponent,
          onChanged: (id) => state.execute(SetComponent(ids, id)),
        ),
        EventTimeFields(
          session: session,
          ids: ids,
          primary: primary.id,
          isTouch: isTouch,
        ),
        ToxenCheckbox(
          label: isOnceMixed ? "Run once (Mixed)" : "Run once",
          help: "Fires one time at the start instead of every frame.",
          value: primary.event.once,
          onChanged: (once) => state.execute(SetOnce(ids, once)),
        ),
        if (component != null && component.arguments.isNotEmpty)
          const InspectorHeading("Properties"),
        if (component != null)
          for (final argument in component.arguments)
            ArgumentEditor(
              key: ValueKey(
                "$idsKey:${primary.id.value}:${argument.identifier}",
              ),
              componentId: component.id,
              imageSource: session.host.imageSource,
              field: ArgumentField(
                argument: argument,
                value: primary.event.data[argument.identifier],
                isMixed: _isMixed(argument),
                isTouch: isTouch,
                isDrawing: state.drawingPath == argument.identifier,
                // Points are placed on the preview for one event at a time
                onDrawingChanged: events.length == 1
                    ? (isDrawing) => state.setDrawingPath(
                        isDrawing ? argument.identifier : null,
                      )
                    : null,
                onChanged: (value) =>
                    state.execute(SetArgument(ids, argument.identifier, value)),
                onStep: (value) => state.execute(
                  SetArgument(ids, argument.identifier, value, merges: false),
                ),
              ),
            )
        else if (isSameComponent)
          Text(
            "\"${primary.component}\" isn't a known component, so its "
            "properties are kept as they are.",
            style: TextStyle(color: colors.textMuted, fontSize: 13),
          )
        else
          Text(
            "These events use different components. Pick one above to give "
            "them all the same, then edit their properties together.",
            style: TextStyle(color: colors.textMuted, fontSize: 13),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ToxenButton(
              label: "Duplicate",
              icon: "copy",
              variant: ToxenButtonVariant.filled,
              compact: !isTouch,
              onPressed: state.duplicateSelection,
            ),
            if (isMulti)
              ToxenButton(
                label: "Copy",
                icon: "clipboard",
                variant: ToxenButtonVariant.light,
                compact: !isTouch,
                onPressed: state.copySelection,
              ),
            ToxenButton(
              label: "Delete",
              icon: "trash",
              variant: ToxenButtonVariant.danger,
              compact: !isTouch,
              onPressed: state.deleteSelection,
            ),
          ],
        ),
      ],
    );
  }

  bool _isMixed(ComponentArgument argument) {
    final first = primary.event.data[argument.identifier];
    return events.any(
      (event) =>
          !storyboardValuesEqual(event.event.data[argument.identifier], first),
    );
  }
}
