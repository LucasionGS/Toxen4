import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Parametric heart outline with bars along the curve normal and an
/// optional opaque fill.
///
/// Port of Toxen3 `Heart.ts` (`VIS-30`), id `heart`.
final class HeartVisualizer implements VisualizerStyle {
  /// Creates the style.
  const HeartVisualizer();

  @override
  String get id => "heart";

  @override
  String get name => "Heart";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
    CommonStyleOptions.opaque,
  ];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P10 Path styles. Port `Heart.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
