import "visualizer_frame.dart";

/// One visualizer style, as Toxen3's `VisualizerRenderer`.
///
/// A style is stateless: everything it needs arrives on the
/// [VisualizerFrame], and it draws through [VisualizerFrame.ctx].
abstract interface class VisualizerStyle {
  /// Id stored in settings, as in Toxen3 (`bottom`, `circle`…).
  String get id;

  /// Name shown in the style picker.
  String get name;

  /// Draws one frame.
  void draw(VisualizerFrame frame);
}
