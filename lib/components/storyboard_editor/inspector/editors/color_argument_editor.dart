import "package:material_ui/material_ui.dart";

import "../argument_editor.dart";

/// A colour argument: a swatch and its hex, which opens `ToxenColorInput`.
/// Values are written as `[r, g, b, 255]`, as Toxen3's `hexToRgbArray` does,
/// and read from a list or a `#hex` string.
class ColorArgumentEditor extends StatelessWidget {
  /// Creates the editor.
  const ColorArgumentEditor(this.field, {super.key});

  final ArgumentField field;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}
