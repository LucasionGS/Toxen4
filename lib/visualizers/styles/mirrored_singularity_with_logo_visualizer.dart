import "../logo.dart";
import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";
import "mirrored_singularity_visualizer.dart";

/// Mirrored Singularity plus the centre logo.
///
/// Port of Toxen3 `MirroredSingularity.ts` (`VIS-24`), id `mirroredsingularitywithlogo`.
/// The logo's size averages over the non-zero bins the bars drew, so it
/// passes `size:` to `drawLogo` instead of using the default.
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
    final size = drawMirroredSingularity(frame);
    if (size == null) return;
    drawLogo(frame, size: size);
  }
}
