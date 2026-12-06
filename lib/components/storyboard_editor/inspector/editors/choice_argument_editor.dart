import "package:material_ui/material_ui.dart";

import "../../../../theme/kit/toxen_select.dart";
import "../../../../toxen/storyboard/storyboard_component.dart";
import "../../../../visualizers/visualizer_registry.dart";
import "../argument_editor.dart";

/// A `select` argument (its `selectData`) or a `visualizerStyle` argument
/// (the built-in visualizers), as a `ToxenSelect`. A value that isn't one
/// of the choices is kept and listed first, as today's event dialog does.
/// An optional argument gets a "Not set" entry that removes it.
class ChoiceArgumentEditor extends StatelessWidget {
  /// Creates the editor.
  const ChoiceArgumentEditor(this.field, {super.key});

  final ArgumentField field;

  @override
  Widget build(BuildContext context) {
    final argument = field.argument;
    final current = field.isMixed || field.value is! String
        ? null
        : field.value as String;
    final isVisualizer = argument.type == ComponentArgumentType.visualizerStyle;
    final choices = isVisualizer
        ? [
            for (final style in builtInVisualizers)
              (value: style.id, label: style.name),
          ]
        : [
            for (final option in argument.selectData)
              (value: option, label: option),
          ];
    final isListed = choices.any((choice) => choice.value == current);
    return ToxenSelect<String?>(
      label: field.isMixed ? "${field.label} (Mixed)" : field.label,
      description: argument.description,
      hint: field.isMixed
          ? "Mixed"
          : argument.placeholder ?? (argument.required ? "Select…" : "Not set"),
      value: current,
      options: [
        if (!argument.required && !field.isMixed)
          const ToxenSelectOption<String?>(value: null, label: "Not set"),
        if (current != null && !isListed)
          ToxenSelectOption<String?>(value: current, label: current),
        for (final choice in choices)
          ToxenSelectOption<String?>(value: choice.value, label: choice.label),
      ],
      onChanged: field.onChanged,
    );
  }
}
