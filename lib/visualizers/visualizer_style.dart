import "visualizer_frame.dart";
import "visualizer_style_option.dart";

/// One visualizer style, as Toxen3's `VisualizerRenderer`.
///
/// A style is stateless: everything it needs arrives on the
/// [VisualizerFrame], and it draws through [VisualizerFrame.ctx]. Animation
/// comes from [VisualizerFrame.time], never from fields on the style.
/// Stateful effects (particles) live in `VisualizerLayer`, as in Toxen3.
///
/// Extension point: a new style is one file in `styles/` implementing this,
/// listed in `builtInVisualizers` (`visualizer_registry.dart`).
abstract interface class VisualizerStyle {
  /// Id stored in settings, as in Toxen3 (`bottom`, `circle`…).
  String get id;

  /// Name shown in the style picker (Toxen3's `VisualizerStyle` enum key,
  /// spaced: "Top And Bottom").
  String get name;

  /// Options the style reads through [VisualizerFrame.option], in the order
  /// the option editor shows them (Toxen3 `visualizerStyleOptions`). Empty
  /// for styles without options.
  List<VisualizerStyleOption> get options;

  /// Draws one frame.
  void draw(VisualizerFrame frame);
}
