import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon_button.dart";

/// A control with a reset button at its right while [canReset], which gives
/// the override back to the level above (the `.visualizer-style-option`
/// layout of Toxen3).
class ResetRow extends StatelessWidget {
  /// Creates a row around [child].
  const ResetRow({
    super.key,
    required this.canReset,
    required this.tooltip,
    required this.onReset,
    required this.child,
  });

  /// Whether the reset button is shown.
  final bool canReset;

  /// Tooltip of the reset button.
  final String tooltip;

  /// Called when the reset button is pressed.
  final VoidCallback onReset;

  /// The control.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!canReset) return child;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 6,
      children: [
        Expanded(child: child),
        ToxenIconButton(
          icon: "arrow-back-up",
          tooltip: tooltip,
          subtle: true,
          onPressed: onReset,
        ),
      ],
    );
  }
}
