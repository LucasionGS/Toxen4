import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Mirrored Singularity plus the centre logo.
///
/// Port of Toxen3 `MirroredSingularity.ts` (`VIS-24`), id `mirroredsingularitywithlogo`.
final class MirroredSingularityWithLogoVisualizer implements VisualizerStyle {
  /// Creates the style.
  const MirroredSingularityWithLogoVisualizer();

  @override
  String get id => "mirroredsingularitywithlogo";

  @override
  String get name => "Mirrored Singularity With Logo";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    // TODO(builder): P9 Bar styles. Port `MirroredSingularity.ts` through `frame.ctx`, as
    // `bottom_visualizer.dart` does.
  }
}
