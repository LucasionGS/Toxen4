import "package:flutter/foundation.dart" show ValueListenable;
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";

/// The small round button that scrolls the song list to the playing song
/// (the mobile layout's "Show playing track"). It fades in while [visible]
/// is true, which the panel sets when the playing song is off screen.
class ShowPlayingButton extends StatelessWidget {
  /// Creates the button.
  const ShowPlayingButton({
    super.key,
    required this.visible,
    required this.onPressed,
  });

  /// Width and height of the button.
  static const size = 48.0;

  /// Whether the button shows.
  final ValueListenable<bool> visible;

  /// Called on tap.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ValueListenableBuilder<bool>(
      valueListenable: visible,
      builder: (context, isVisible, child) => IgnorePointer(
        ignoring: !isVisible,
        child: AnimatedOpacity(
          duration: ToxenMetrics.normal,
          opacity: isVisible ? 1 : 0,
          child: AnimatedScale(
            duration: ToxenMetrics.normal,
            curve: ToxenMetrics.spring,
            scale: isVisible ? 1 : 0.6,
            child: child,
          ),
        ),
      ),
      child: Semantics(
        button: true,
        label: "Show playing track",
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.primaryBg,
              shape: BoxShape.circle,
              border: Border.all(color: colors.accentColor, width: 2),
              boxShadow: [
                BoxShadow(
                  color: colors.shadowAccentColor,
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: SizedBox.square(
              dimension: size,
              child: Center(
                child: ToxenIcon(
                  "current-location",
                  size: 22,
                  color: colors.accentColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
