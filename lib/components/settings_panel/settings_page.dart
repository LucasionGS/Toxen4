import "package:material_ui/material_ui.dart";

import "../../theme/toxen_text_styles.dart";
import "mobile_settings_page.dart";

/// The content of one settings tab: an `h2` title above the tab's controls,
/// spaced like Toxen3's stacked `Checkbox` + `sup` pairs.
///
/// Pass `title: null` for a tab whose heading is drawn by its parent. In a
/// phone settings page the heading is left out when it repeats the page's
/// title bar.
class SettingsPage extends StatelessWidget {
  /// Creates a page titled [title] around [children].
  const SettingsPage({super.key, this.title, required this.children});

  /// Heading of the tab; null = none.
  final String? title;

  /// The controls, top to bottom.
  final List<Widget> children;

  /// Vertical space between two controls.
  static const controlGap = 20.0;

  @override
  Widget build(BuildContext context) {
    final heading = title == MobileSettingsPageScope.titleOf(context)
        ? null
        : title;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (heading != null)
          Padding(
            padding: const EdgeInsets.only(bottom: controlGap),
            child: Text(heading, style: context.toxenText.h2),
          ),
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(height: controlGap),
          children[i],
        ],
      ],
    );
  }
}
