import "package:material_ui/material_ui.dart";

import "../../../../theme/kit/toxen_button.dart";
import "../../../../theme/toxen_colors.dart";
import "../../../../toxen/storyboard/storyboard_values.dart";
import "../../model/point_data.dart";
import "../argument_editor.dart";
import "../inspector_widgets.dart";

/// A path argument: how many points it has and three buttons. "Draw on
/// preview" turns on drawing, where a click on the preview adds a point and a
/// right-click or long-press on a point removes it (`PreviewHandles`).
/// "Remove last" and "Clear" edit the list here.
///
/// An unset path shows the component's default points, as the preview does,
/// and the first edit stores the list. With [ArgumentField.isMixed] the point
/// count is unknown, so "Remove last" is off and "Clear" empties every
/// selected event's path. Drawing needs one selected event, so it is off
/// when [ArgumentField.onDrawingChanged] is null.
class PathArgumentEditor extends StatelessWidget {
  /// Creates the editor.
  const PathArgumentEditor(this.field, {super.key});

  final ArgumentField field;

  // What the preview shows: the value, else the default
  List<StoryboardPoint> get _points =>
      PointData.tryPath(field.value) ??
      PointData.tryPath(field.argument.defaultValue) ??
      const [];

  // A button press, so each is an undo step of its own
  void _set(List<StoryboardPoint> points) =>
      field.changeAsStep(PointData.pathData(points));

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final points = _points;
    final isEmpty = points.isEmpty && !field.isMixed;
    final onDrawing = field.onDrawingChanged;
    final count = field.isMixed
        ? "Different paths"
        : "${points.length} ${points.length == 1 ? "point" : "points"}";
    return InspectorFrame(
      label: field.label,
      description: field.isDrawing
          ? "Click the preview to add a point. Right-click or long-press a "
                "point to remove it. Esc stops drawing."
          : field.argument.description,
      isMixed: field.isMixed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(
            count,
            style: TextStyle(color: colors.textSecondary, fontSize: 13),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ToxenButton(
                label: field.isDrawing ? "Stop drawing" : "Draw on preview",
                icon: "edit",
                variant: field.isDrawing
                    ? ToxenButtonVariant.filled
                    : ToxenButtonVariant.light,
                compact: !field.isTouch,
                onPressed: onDrawing == null || field.isMixed
                    ? null
                    : () => onDrawing(!field.isDrawing),
              ),
              ToxenButton(
                label: "Remove last",
                icon: "arrow-back-up",
                variant: ToxenButtonVariant.light,
                compact: !field.isTouch,
                onPressed: isEmpty || field.isMixed
                    ? null
                    : () => _set(points.sublist(0, points.length - 1)),
              ),
              ToxenButton(
                label: "Clear",
                icon: "trash",
                variant: ToxenButtonVariant.danger,
                compact: !field.isTouch,
                onPressed: isEmpty ? null : () => _set(const []),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
