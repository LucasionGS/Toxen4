import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Concentric rings, each driven by a group of bins.
///
/// Port of Toxen3 `Rings.ts` (`VIS-32`), id `rings`.
final class RingsVisualizer implements VisualizerStyle {
  /// Creates the style.
  const RingsVisualizer();

  @override
  String get id => "rings";

  @override
  String get name => "Rings";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
  ];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P10 Path styles. Port `Rings.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
