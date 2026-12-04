import "package:flutter_svg/flutter_svg.dart";
import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";

/// A Tabler outline icon, drawn from `assets/icons/tabler/<name>.svg`.
///
/// [name] is the Tabler name in kebab case (`player-play`, `chevron-down`).
/// Icons the UI uses are listed in `tool/tabler_icons/icons.txt`; an unknown
/// name draws an empty box and asserts in debug builds.
class ToxenIcon extends StatelessWidget {
  /// Creates an icon. The size defaults to [defaultSize] (Toxen3's `1em`)
  /// and the colour to the ambient [IconTheme] colour, or the primary text
  /// colour outside one.
  const ToxenIcon(this.name, {super.key, this.size, this.color});

  /// Icon size when none is given, the body font size of Toxen3 (`1em`).
  static const defaultSize = 18.0;

  /// Folder the SVGs are bundled in.
  static const assetFolder = "assets/icons/tabler";

  /// Tabler name of the icon.
  final String name;

  /// Width and height in logical pixels.
  final double? size;

  /// Stroke colour; null = the ambient [IconTheme] colour.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final resolvedSize = size ?? defaultSize;
    final resolvedColor =
        color ?? iconTheme.color ?? context.toxenColors.textPrimary;
    return SvgPicture.asset(
      "$assetFolder/$name.svg",
      width: resolvedSize,
      height: resolvedSize,
      theme: SvgTheme(currentColor: resolvedColor),
      excludeFromSemantics: true,
      errorBuilder: (context, error, stackTrace) {
        assert(false, "Unknown Tabler icon: $name");
        return SizedBox.square(dimension: resolvedSize);
      },
    );
  }
}
