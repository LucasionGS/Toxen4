import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Singularity plus the Toxen logo in the centre (`drawLogo`, `logo.dart`).
///
/// Port of Toxen3 `Singularity.ts` (`VIS-22`), id `circlelogo`.
final class SingularityWithLogoVisualizer implements VisualizerStyle {
  /// Creates the style.
  const SingularityWithLogoVisualizer();

  @override
  String get id => "circlelogo";

  @override
  String get name => "Singularity With Logo";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P9 Bar styles. Port `Singularity.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
