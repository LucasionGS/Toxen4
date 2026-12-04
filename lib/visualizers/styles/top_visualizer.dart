import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Bars hanging from the top edge.
///
/// Port of Toxen3 `Top.ts` (`VIS-17`), id `top`.
final class TopVisualizer implements VisualizerStyle {
  /// Creates the style.
  const TopVisualizer();

  @override
  String get id => "top";

  @override
  String get name => "Top";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P9 Bar styles. Port `Top.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
