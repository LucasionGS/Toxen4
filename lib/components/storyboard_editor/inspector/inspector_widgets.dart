import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_icon.dart";
import "../../../theme/kit/toxen_icon_button.dart";
import "../../../theme/toxen_colors.dart";
import "../model/component_catalog.dart";

// Category icons whose Tabler file isn't bundled yet, and what stands in for
// them. Entries go when the icons are added to `assets/icons/tabler/`.
const _iconFallbacks = {
  "activity": "heartbeat",
  "sparkles": "star",
  "help": "info-circle",
};

/// The Tabler icon of [category], or a bundled stand-in while its own icon
/// isn't in the assets.
String categoryIconName(ComponentCategory category) =>
    _iconFallbacks[category.icon] ?? category.icon;

/// A rounded square in the colour of [category] with its icon, which marks a
/// component in the picker, the inspector header and the clips.
class CategoryBadge extends StatelessWidget {
  /// Creates a badge of [size] dp.
  const CategoryBadge({super.key, required this.category, this.size = 28});

  /// The category to draw.
  final ComponentCategory category;

  /// Width and height.
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.colorValue);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        border: Border.all(color: color.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      alignment: Alignment.center,
      child: ToxenIcon(
        categoryIconName(category),
        size: size * 0.6,
        color: color,
      ),
    );
  }
}

/// The label row, the control, and the help line of an inspector field: the
/// label in the accent colour with a "Mixed" tag when the selected events
/// differ, an optional [trailing] action, and the [description] under the
/// control.
class InspectorFrame extends StatelessWidget {
  /// Creates a frame around [child].
  const InspectorFrame({
    super.key,
    required this.label,
    required this.child,
    this.description,
    this.isMixed = false,
    this.trailing,
  });

  /// The label.
  final String label;

  /// Whether to show the "Mixed" tag.
  final bool isMixed;

  /// A small action at the end of the label row.
  final Widget? trailing;

  /// The help line under the control.
  final String? description;

  /// The control.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final help = description;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  spacing: 8,
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.accentColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (isMixed) const MixedTag(),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
        child,
        if (help != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              help,
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

/// The "Mixed" tag next to a label whose value differs between the selected
/// events.
class MixedTag extends StatelessWidget {
  /// Creates the tag.
  const MixedTag({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: colors.accentColorDim,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        "Mixed",
        style: TextStyle(
          color: colors.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// A heading line in the inspector (`Properties`, `Timing`).
class InspectorHeading extends StatelessWidget {
  /// Creates the heading.
  const InspectorHeading(this.text, {super.key});

  /// The text.
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        color: context.toxenColors.textMuted,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1,
      ),
    );
  }
}

/// The small "x" at the end of an argument's label row, which removes the
/// argument from the selected events.
class ClearArgumentButton extends StatelessWidget {
  /// Creates the button.
  const ClearArgumentButton({super.key, required this.onPressed});

  /// Called when it is pressed.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ToxenIconButton(
      icon: "x",
      tooltip: "Clear",
      size: 24,
      iconSize: 14,
      subtle: true,
      onPressed: onPressed,
    );
  }
}
