import "package:material_ui/material_ui.dart";

import "../../../../theme/kit/toxen_color_input.dart";
import "../../../../toxen/storyboard/storyboard_values.dart";
import "../argument_editor.dart";
import "../inspector_widgets.dart";

/// A colour argument: a swatch and its hex, which opens `ToxenColorInput`
/// (saturation box, hue bar and swatches). Values are written as
/// `[r, g, b, 255]`, as Toxen3's `hexToRgbArray` does, and read from a list
/// or a `#hex` string.
///
/// An unset colour shows white and stays unset until it is changed. The
/// clear button removes it again. With [ArgumentField.isMixed] the picker is
/// dimmed under a "Mixed" tag.
class ColorArgumentEditor extends StatelessWidget {
  /// Creates the editor.
  const ColorArgumentEditor(this.field, {super.key});

  final ArgumentField field;

  /// Reads a stored colour value, or null when it isn't one.
  static Color? readColor(Object? value) {
    final color = value is String
        ? StoryboardColor.tryParseHex(value)
        : StoryboardColor.tryFromList(value);
    if (color == null) return null;
    return Color.fromARGB(
      255,
      color.red.round().clamp(0, 255),
      color.green.round().clamp(0, 255),
      color.blue.round().clamp(0, 255),
    );
  }

  /// The stored form of [color]: `[r, g, b, 255]`.
  static List<int> toStored(Color color) => [
    (color.r * 255).round(),
    (color.g * 255).round(),
    (color.b * 255).round(),
    255,
  ];

  @override
  Widget build(BuildContext context) {
    final color = readColor(field.value) ?? const Color(0xFFFFFFFF);
    final isDimmed = field.isMixed || field.value == null;
    return InspectorFrame(
      label: field.label,
      description: field.argument.description,
      isMixed: field.isMixed,
      trailing: field.argument.required || field.value == null
          ? null
          : ClearArgumentButton(onPressed: () => field.onChanged(null)),
      child: Opacity(
        opacity: isDimmed ? 0.55 : 1,
        child: ToxenColorInput(
          value: color,
          onChanged: (picked) => field.onChanged(toStored(picked)),
        ),
      ),
    );
  }
}
