import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";

/// The label, help line and error line around a form control, shared by the
/// kit's inputs (`docs/toxen3-design.md` §3.5, §4.9).
class ToxenField extends StatelessWidget {
  /// Creates a labelled field around [child].
  const ToxenField({
    super.key,
    required this.child,
    this.label,
    this.description,
    this.error,
  });

  /// Control the label belongs to.
  final Widget child;

  /// Label above the control: 14 px, 600, accent.
  final String? label;

  /// Help line under the control: 12 px, muted (Toxen3's `sup`).
  final String? description;

  /// Error line under the control, in the error colour; replaces
  /// [description].
  final String? error;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final labelText = label;
    final errorText = error;
    final helpText = errorText ?? description;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (labelText != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              labelText,
              style: TextStyle(
                color: colors.accentColor,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        child,
        if (helpText != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              helpText,
              style: TextStyle(
                color: errorText != null ? colors.errorColor : colors.textMuted,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
      ],
    );
  }
}
