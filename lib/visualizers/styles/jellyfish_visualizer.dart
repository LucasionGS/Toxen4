import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Jellyfish with a reactive bell and flowing tentacles. "Swimming" drifts
/// it round the screen.
///
/// Port of Toxen3 `Jellyfish.ts` (`VIS-35`), id `jellyfish`.
final class JellyfishVisualizer implements VisualizerStyle {
  /// Creates the style.
  const JellyfishVisualizer();

  @override
  String get id => "jellyfish";

  @override
  String get name => "Jellyfish";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
    BooleanStyleOption(name: "Swimming", key: "swimming", defaultValue: false),
  ];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P10 Path styles. Port `Jellyfish.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
