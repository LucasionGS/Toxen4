import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Analog clock of the local time with frequency bars round the rim. Draws
/// its numbers with `ctx.fillText`.
///
/// Port of Toxen3 `Clock.ts` (`VIS-34`), id `clock`.
final class ClockVisualizer implements VisualizerStyle {
  /// Creates the style.
  const ClockVisualizer();

  @override
  String get id => "clock";

  @override
  String get name => "Clock";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
    SongImageStyleOption(name: "Center Image", key: "centerImage"),
  ];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P11 Image styles. Port `Clock.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
