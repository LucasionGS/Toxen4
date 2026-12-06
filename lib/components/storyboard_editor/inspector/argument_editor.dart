import "package:material_ui/material_ui.dart";

import "../../../toxen/storyboard/storyboard_component.dart";
import "../../edit_song/background_file_source.dart";
import "editors/choice_argument_editor.dart";
import "editors/color_argument_editor.dart";
import "editors/image_argument_editor.dart";
import "editors/number_argument_editor.dart";

/// One argument's input: the spec, the current value and where changes go.
/// Every per-type editor takes one.
final class ArgumentField {
  /// Creates a field.
  const ArgumentField({
    required this.argument,
    required this.value,
    required this.onChanged,
    this.isMixed = false,
    this.isTouch = false,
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

  /// Called on every change, as the user types or drags, with the new value.
  /// Null removes the argument. The inspector turns it into a `SetArgument`,
  /// and edits in a row merge into one undo step.
  final ValueChanged<Object?> onChanged;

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
    // TODO(builder): switch over field.argument.type
    return switch (field.argument.type) {
      ComponentArgumentType.number => NumberArgumentEditor(field, range: null),
      ComponentArgumentType.color => ColorArgumentEditor(field),
      ComponentArgumentType.select ||
      ComponentArgumentType.visualizerStyle => ChoiceArgumentEditor(field),
      ComponentArgumentType.selectImage => ImageArgumentEditor(
        field,
        source: imageSource,
      ),
      ComponentArgumentType.string ||
      ComponentArgumentType.boolean => const SizedBox.shrink(),
    };
  }
}
