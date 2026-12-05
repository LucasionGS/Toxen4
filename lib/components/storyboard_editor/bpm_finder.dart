import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/toxen_colors.dart";
import "storyboard_editor_controller.dart";

/// The tap-tempo box (Toxen3 `BPMFinder`, design §4.29; `SB-30`): the
/// tempo in big amber digits, the tap count and first-tap offset, Tap and
/// Clear, and Apply BPM / Apply Offset once there is a tempo. T taps too
/// (handled by the editor's keys).
class BpmFinder extends StatelessWidget {
  /// Creates the finder for [controller].
  const BpmFinder({super.key, required this.controller});

  final StoryboardEditorController controller;

  // `#ffc107` and its tints (`BPMFinder.scss`)
  static const _amber = Color(0xFFFFC107);
  static const _monoFallback = ["Consolas", "monospace"];

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final tapper = controller.tapper;
        final count = tapper.taps.length;
        final hasBpm = tapper.bpm > 0;
        final first = tapper.firstTap;
        final offset = first == null
            ? ""
            : " | Offset: ${(first / 1000).toStringAsFixed(3)}s";
        final dimmed = TextStyle(fontSize: 12, color: colors.textMuted);
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                _amber.withValues(alpha: 0.08),
                _amber.withValues(alpha: 0.03),
              ],
            ),
            border: Border.all(color: _amber.withValues(alpha: 0.25)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: 6,
                children: [
                  Text(
                    hasBpm ? "${tapper.roundedBpm}" : "--",
                    style: const TextStyle(
                      fontFamily: "JetBrains Mono",
                      fontFamilyFallback: _monoFallback,
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      height: 1,
                      color: _amber,
                    ),
                  ),
                  Text(
                    "BPM",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1,
                      color: _amber.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "$count tap${count == 1 ? "" : "s"}$offset",
                    style: dimmed,
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: "Press "),
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: _Kbd(colors: colors),
                        ),
                        const TextSpan(text: " or click to tap"),
                      ],
                    ),
                    style: dimmed,
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  ToxenButton(
                    label: "Tap",
                    variant: ToxenButtonVariant.filled,
                    onPressed: controller.tapTempo,
                  ),
                  ToxenButton(
                    label: "Clear",
                    variant: ToxenButtonVariant.light,
                    onPressed: controller.clearTaps,
                  ),
                ],
              ),
              if (hasBpm)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    ToxenButton(
                      label: "Apply BPM (${tapper.roundedBpm})",
                      txStyle: ToxenTxStyle.action,
                      compact: true,
                      onPressed: () =>
                          controller.bpm = tapper.roundedBpm.toDouble(),
                    ),
                    if (first != null)
                      ToxenButton(
                        label:
                            "Apply Offset (${(first / 1000).toStringAsFixed(3)}s)",
                        variant: ToxenButtonVariant.filled,
                        compact: true,
                        onPressed: () => controller.bpmOffset = Duration(
                          microseconds: (first * 1000).round(),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The `kbd` chip around "T".
class _Kbd extends StatelessWidget {
  const _Kbd({required this.colors});

  final ToxenColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        "T",
        style: TextStyle(
          fontFamily: "JetBrains Mono",
          fontFamilyFallback: BpmFinder._monoFallback,
          fontSize: 10,
          color: colors.textSecondary,
        ),
      ),
    );
  }
}
