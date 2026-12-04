import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Bars mirrored up and down from the horizontal centre line.
///
/// Port of Toxen3 `Center.ts` (`VIS-20`), id `center`.
final class CenterVisualizer implements VisualizerStyle {
  /// Creates the style.
  const CenterVisualizer();

  @override
  String get id => "center";

  @override
  String get name => "Center";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P9 Bar styles. Port `Center.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
