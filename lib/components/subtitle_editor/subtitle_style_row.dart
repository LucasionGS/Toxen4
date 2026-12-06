import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_checkbox.dart";
import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_icon_button.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/subtitles/subtitle_draft.dart";
import "subtitle_editor_controller.dart";
import "subtitle_editor_metrics.dart";
import "subtitle_style_form.dart";
import "subtitle_timestamp_input.dart";

/// A TST style change in the cue list: the time it starts applying, whether
/// it resets earlier changes, and its options (Toxen3 `SubtitleStyleRow.tsx`;
/// `SUB-13`).
class SubtitleStyleRow extends StatelessWidget {
  /// Creates the row for [event].
  const SubtitleStyleRow({
    super.key,
    required this.controller,
    required this.event,
  });

  /// The editor.
  final SubtitleEditorController controller;

  /// The style change shown.
  final DraftStyleEvent event;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final isMobile = ToxenLayoutScope.isMobileOf(context);
    final size = SubtitleEditorMetrics.buttonSize(isMobile: isMobile);
    final iconSize = SubtitleEditorMetrics.iconSize(isMobile: isMobile);
    return CustomPaint(
      foregroundPainter: _DashedBorderPainter(
        color: colors.accentColorDim,
        radius: ToxenMetrics.radius,
      ),
      child: Container(
        padding: const EdgeInsets.all(ToxenMetrics.space8),
        decoration: BoxDecoration(
          color: colors.accentColor.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(ToxenMetrics.radius),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: ToxenMetrics.space6,
              runSpacing: ToxenMetrics.space4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ToxenIcon("palette", size: 16, color: colors.accentColor),
                Text(
                  "STYLE CHANGE",
                  style: TextStyle(
                    color: colors.accentColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
                SubtitleTimestampInput(
                  width: isMobile
                      ? SubtitleTimestampInput.touchWidth
                      : SubtitleTimestampInput.defaultWidth,
                  value: event.time,
                  onCommit: (time) => controller.updateStyleEvent(
                    event.uid,
                    time: time,
                    commit: true,
                  ),
                ),
                ToxenIconButton(
                  icon: "clock",
                  size: size,
                  iconSize: iconSize,
                  subtle: !isMobile,
                  tooltip: "Set to playhead",
                  onPressed: () => controller.updateStyleEvent(
                    event.uid,
                    time: controller.playhead,
                    commit: true,
                  ),
                ),
                ToxenCheckbox(
                  label: "Reset previous style changes",
                  value: event.reset,
                  onChanged: (value) => controller.updateStyleEvent(
                    event.uid,
                    reset: value,
                    commit: true,
                  ),
                ),
                ToxenIconButton(
                  icon: "trash",
                  size: size,
                  iconSize: iconSize,
                  subtle: !isMobile,
                  danger: true,
                  tooltip: "Delete style change",
                  onPressed: () => controller.removeStyleEvent(event.uid),
                ),
              ],
            ),
            const SizedBox(height: ToxenMetrics.space8),
            SubtitleStyleForm(
              compact: true,
              style: event.style,
              onChanged: (field, value) =>
                  controller.setStyleEventStyle(event.uid, field, value),
            ),
          ],
        ),
      ),
    );
  }
}

/// A 1 px dashed rounded border (`border: 1px dashed`).
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  static const _dash = 4.0;
  static const _gap = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = distance + _dash;
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance = end + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
