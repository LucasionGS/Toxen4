import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_select.dart";

/// A select over fixed numbers (`Low (0.5x)`, `Normal (1x)`…) with
/// `<Default>` for "inherit", as Edit Song's effect selects.
class NumberChoiceSelect extends StatelessWidget {
  /// Creates a select over [choices] showing [value].
  const NumberChoiceSelect({
    super.key,
    required this.label,
    required this.choices,
    required this.value,
    required this.onChanged,
    this.description,
    this.icon,
  });

  /// Label above the select.
  final String label;

  /// The numbers and their texts, in order.
  final List<(double, String)> choices;

  /// The override: null = inherit. A number that isn't a choice (set by
  /// Toxen3 or a storyboard) is shown as it is.
  final double? value;

  /// Called with the chosen number, null for `<Default>`.
  final ValueChanged<double?> onChanged;

  /// Help line under the select.
  final String? description;

  /// Tabler icon name before the chosen text.
  final String? icon;

  static String _key(double? value) => value == null ? "" : "$value";

  @override
  Widget build(BuildContext context) {
    final current = value;
    final iconName = icon;
    final isListed = current == null || choices.any((c) => c.$1 == current);
    return ToxenSelect<String>(
      label: label,
      description: description,
      leading: iconName == null ? null : ToxenIcon(iconName, size: 16),
      options: [
        const ToxenSelectOption(value: "", label: "<Default>"),
        for (final (number, text) in choices)
          ToxenSelectOption(value: _key(number), label: text),
        if (!isListed)
          ToxenSelectOption(value: _key(current), label: "$current"),
      ],
      value: _key(current),
      onChanged: (chosen) =>
          onChanged(chosen.isEmpty ? null : double.parse(chosen)),
    );
  }
}
