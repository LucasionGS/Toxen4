import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Draws no bars (Toxen3 `VisualizerStyle.None`, `VIS-14`). The dim,
/// particles and floating title still run, because `VisualizerLayer` draws
/// those around the style.
final class NoneVisualizer implements VisualizerStyle {
  /// Creates the style.
  const NoneVisualizer();

  @override
  String get id => "none";

  @override
  String get name => "None";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {}
}
