import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_checkbox.dart";
import "../../../theme/kit/toxen_text_input.dart";
import "../../../toxen/storyboard/storyboard_component.dart";
import "../../edit_song/background_file_source.dart";
import "../model/component_catalog.dart";
import "editors/choice_argument_editor.dart";
import "editors/color_argument_editor.dart";
import "editors/image_argument_editor.dart";
import "editors/number_argument_editor.dart";
import "editors/path_argument_editor.dart";
import "editors/point_argument_editor.dart";
import "inspector_widgets.dart";

/// One argument's input: the spec, the current value and where changes go.
/// Every per-type editor takes one.
final class ArgumentField {
  /// Creates a field.
  const ArgumentField({
    required this.argument,
    required this.value,
    required this.onChanged,
    this.onStep,
    this.isMixed = false,
    this.isTouch = false,
    this.isDrawing = false,
    this.onDrawingChanged,
  });

  final ComponentArgument argument;

  /// The value in the event's `data`, or null when it is unset. With
  /// [isMixed] it is the primary event's value.
  final Object? value;

  /// Whether the selected events have different values. The editor then
  /// shows a "Mixed" placeholder and sets them all on change.
  final bool isMixed;

  /// Whether to use touch sizes (the mobile inspector sheet).
  final bool isTouch;

  /// Whether a click on the preview adds a point to this `path` argument
  /// (`EditorState.drawingPath`).
  final bool isDrawing;

  /// Starts or stops drawing this `path` argument on the preview. Null when
  /// there is no preview to draw on.
  final ValueChanged<bool>? onDrawingChanged;

  /// Called on every change, as the user types or drags, with the new value.
  /// Null removes the argument. The inspector turns it into a `SetArgument`,
  /// and edits in a row merge into one undo step.
  final ValueChanged<Object?> onChanged;

  /// Like [onChanged], but the change is an undo step of its own and doesn't
  /// merge with the edits before it. For a button, as opposed to typing or
  /// dragging. Null = use [onChanged].
  final ValueChanged<Object?>? onStep;

  /// Changes the value as an undo step of its own, see [onStep].
  void changeAsStep(Object? value) => (onStep ?? onChanged)(value);

  /// The label, with " *" for a required argument.
  String get label => "${argument.name}${argument.required ? " *" : ""}";
}

/// The input for one component argument, chosen by
/// [ComponentArgument.type]. Today's `_ArgumentField` from the event dialog
/// becomes this.
///
/// | type | editor |
/// |---|---|
/// | string | `ToxenTextInput` (multi-line for `text`) |
/// | number | [NumberArgumentEditor]: a slider plus a field with a range, a field alone without one |
/// | color | [ColorArgumentEditor]: a swatch and hex, opening `ToxenColorInput` |
/// | boolean | `ToxenCheckbox` |
/// | select, visualizerStyle | [ChoiceArgumentEditor] |
/// | selectImage | [ImageArgumentEditor]: a thumbnail and `BackgroundFileSelector` |
/// | point | [PointArgumentEditor]: X and Y fields, 0 to 1; the point is also dragged on the preview |
/// | path | [PathArgumentEditor]: the point count and "Draw on preview", "Remove last" and "Clear" |
///
/// To support a new `ComponentArgumentType`, add an editor under `editors/`
/// and one case here.
class ArgumentEditor extends StatelessWidget {
  /// Creates the editor of [field] for an event of [componentId].
  const ArgumentEditor({
    super.key,
    required this.componentId,
    required this.field,
    required this.imageSource,
  });

  /// The component, for `ComponentCatalog.range`.
  final String componentId;

  final ArgumentField field;

  /// The song folder's images, for `selectImage`.
  final BackgroundFileSource imageSource;

  @override
  Widget build(BuildContext context) {
    final argument = field.argument;
    return switch (argument.type) {
      ComponentArgumentType.number => NumberArgumentEditor(
        field,
        range: ComponentCatalog.range(componentId, argument.identifier),
      ),
      ComponentArgumentType.color => ColorArgumentEditor(field),
      ComponentArgumentType.select ||
      ComponentArgumentType.visualizerStyle => ChoiceArgumentEditor(field),
      ComponentArgumentType.selectImage => ImageArgumentEditor(
        field,
        source: imageSource,
      ),
      ComponentArgumentType.string => _StringEditor(field),
      ComponentArgumentType.point => PointArgumentEditor(field),
      ComponentArgumentType.path => PathArgumentEditor(field),
      ComponentArgumentType.boolean => ToxenCheckbox(
        label: field.isMixed ? "${field.label} (Mixed)" : field.label,
        help: argument.description,
        value: field.value == true,
        onChanged: field.onChanged,
      ),
    };
  }
}

/// A text argument. Clearing the field removes the argument. The `text`
/// argument of the Text component is multi-line.
class _StringEditor extends StatefulWidget {
  const _StringEditor(this.field);

  final ArgumentField field;

  @override
  State<_StringEditor> createState() => _StringEditorState();
}

class _StringEditorState extends State<_StringEditor> {
  late final _controller = TextEditingController(text: _shown());

  ArgumentField get _field => widget.field;

  String _shown() {
    final value = _field.value;
    return _field.isMixed || value == null ? "" : "$value";
  }

  @override
  void didUpdateWidget(_StringEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    // An edit made elsewhere (undo, the timeline) reaches the field
    if (_controller.text != _shown()) _controller.text = _shown();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final argument = _field.argument;
    final isMultiline = argument.identifier == "text";
    return InspectorFrame(
      label: _field.label,
      description: argument.description,
      isMixed: _field.isMixed,
      child: ToxenTextInput(
        controller: _controller,
        hint: _field.isMixed ? "Mixed" : argument.placeholder,
        minLines: isMultiline ? 2 : 1,
        maxLines: isMultiline ? 6 : 1,
        onChanged: (text) => _field.onChanged(text.isEmpty ? null : text),
      ),
    );
  }
}
