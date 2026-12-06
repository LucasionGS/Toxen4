import "package:material_ui/material_ui.dart";

import "../argument_editor.dart";

/// A number argument: a `ToxenSlider` over [range] next to a field, or just
/// the field when there is no range. Whole numbers are stored as ints, as
/// today's event dialog does, so files keep `1` and don't get `1.0`.
class NumberArgumentEditor extends StatelessWidget {
  /// Creates the editor.
  const NumberArgumentEditor(this.field, {super.key, required this.range});

  final ArgumentField field;

  /// The slider range from `ComponentCatalog.range`, or null.
  final ({double min, double max})? range;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}
