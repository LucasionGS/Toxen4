import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Horizontal bars from the left and right edges, alternating bins per
/// side.
///
/// Port of Toxen3 `Sides.ts` (`VIS-19`), id `sides`.
final class SidesVisualizer implements VisualizerStyle {
  /// Creates the style.
  const SidesVisualizer();

  @override
  String get id => "sides";

  @override
  String get name => "Sides";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P9 Bar styles. Port `Sides.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
