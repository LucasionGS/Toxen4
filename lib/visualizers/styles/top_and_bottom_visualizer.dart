import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Mirrored bars on the top and bottom edges.
///
/// Port of Toxen3 `TopAndBottom.ts` (`VIS-18`), id `topbottom`.
final class TopAndBottomVisualizer implements VisualizerStyle {
  /// Creates the style.
  const TopAndBottomVisualizer();

  @override
  String get id => "topbottom";

  @override
  String get name => "Top And Bottom";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P9 Bar styles. Port `TopAndBottom.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
