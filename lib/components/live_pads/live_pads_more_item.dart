import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/kit/toxen_press_focus.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../shell/toxen_scope.dart";

/// The "Live pads" row of the phone's More sheet: turns Live mode on or off
/// and then calls [onDone] (the sheet closes, so the pads show).
class LivePadsMoreItem extends StatelessWidget {
  /// Creates the row.
  const LivePadsMoreItem({super.key, required this.onDone});

  /// Called after the toggle.
  final VoidCallback onDone;

  // Matches the sheet's section rows
  static const _height = 58.0;
  static const _pressScale = 0.98;

  @override
  Widget build(BuildContext context) {
    final controller = ToxenScope.of(context).livePads;
    final colors = context.toxenColors;
    final text = context.toxenText.body;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: ToxenInteractive(
          onTap: () {
            controller.toggle();
            onDone();
          },
          canRequestFocus: false,
          semanticsLabel: "Live pads",
          semanticsToggled: controller.isOn,
          builder: (context, state) => ToxenPressEffect(
            pressed: state.pressed,
            scale: _pressScale,
            borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
            child: Container(
              constraints: const BoxConstraints(minHeight: _height),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: colors.surfaceBg,
                borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
              ),
              child: Row(
                children: [
                  ToxenIcon("layout-grid", size: 20, color: colors.accentColor),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      "Live pads",
                      style: text.copyWith(fontSize: 15),
                    ),
                  ),
                  Text(
                    controller.isOn ? "On" : "Off",
                    style: text.copyWith(
                      fontSize: 12.5,
                      color: controller.isOn
                          ? colors.accentColor
                          : colors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
