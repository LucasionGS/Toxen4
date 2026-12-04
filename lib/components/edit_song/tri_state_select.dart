import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_select.dart";

/// A select with `<Default>`, Enabled and Disabled for a setting that a song
/// can override or inherit: null = inherit, explicit true and false win
/// (`ED-12`).
class TriStateSelect extends StatelessWidget {
  /// Creates a select showing [value].
  const TriStateSelect({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.description,
    this.icon,
    this.defaultLabel = "<Default>",
  });

  /// Label above the select.
  final String label;

  /// The override: null = inherit.
  final bool? value;

  /// Called with the new override; null = inherit.
  final ValueChanged<bool?> onChanged;

  /// Help line under the select.
  final String? description;

  /// Tabler icon name before the chosen text.
  final String? icon;

  /// Text of the inherit choice, such as `<Default> (Enabled)`.
  final String defaultLabel;

  @override
  Widget build(BuildContext context) {
    final iconName = icon;
    return ToxenSelect<String>(
      label: label,
      description: description,
      leading: iconName == null ? null : ToxenIcon(iconName, size: 16),
      options: [
        ToxenSelectOption(value: "", label: defaultLabel),
        const ToxenSelectOption(value: "enabled", label: "Enabled"),
        const ToxenSelectOption(value: "disabled", label: "Disabled"),
      ],
      value: switch (value) {
        true => "enabled",
        false => "disabled",
        null => "",
      },
      onChanged: (chosen) => onChanged(switch (chosen) {
        "enabled" => true,
        "disabled" => false,
        _ => null,
      }),
    );
  }
}
