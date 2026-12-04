import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Spectrum bars rising from the top edge of the progress bar across its
/// width (`frame.progressBarTop`, `progressBarLeft`). Default and fallback
/// style.
///
/// Port of Toxen3 `ProgressBar.ts` (`VIS-15`), id `progressbar`.
final class ProgressBarVisualizer implements VisualizerStyle {
  /// Creates the style.
  const ProgressBarVisualizer();

  @override
  String get id => "progressbar";

  @override
  String get name => "Progress Bar";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P9 Bar styles. Port `ProgressBar.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
