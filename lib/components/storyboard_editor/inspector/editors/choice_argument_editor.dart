import "package:material_ui/material_ui.dart";

import "../argument_editor.dart";

/// A `select` argument (its `selectData`) or a `visualizerStyle` argument
/// (the built-in visualizers), as a `ToxenSelect`. A value that isn't one
/// of the choices is kept and listed first, as today's event dialog does.
class ChoiceArgumentEditor extends StatelessWidget {
  /// Creates the editor.
  const ChoiceArgumentEditor(this.field, {super.key});

  final ArgumentField field;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}
